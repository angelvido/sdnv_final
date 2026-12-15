#!/usr/bin/env python3
"""Apply or remove the optional ECMP policy on the running WAN switches."""

import argparse
from contextlib import ExitStack
import fcntl
import ipaddress
import json
from pathlib import Path
import sys

from p4utils.utils.p4runtime_API import api


RULES_DIR = Path(__file__).resolve().parents[1] / "json"


def load_policy(site):
    with (RULES_DIR / f"sdedge{site}" / "balanceo.json").open() as source:
        policy = json.load(source)
    match = policy["match"]
    prefix = ipaddress.IPv4Network(match["ipv4_dst"])
    remote_site = 3 - site
    if (
        policy["priority"] != 44000
        or match["in_port"] != 1
        or match["eth_type"] != 0x0800
        or prefix != ipaddress.IPv4Network(f"10.20.{remote_site}.0/24")
    ):
        raise ValueError(f"Sede {site}: la regla debe seleccionar el prefijo remoto con prioridad 44000.")

    action, = policy["actions"]
    count = action["n_caminos"]
    buckets = action["cubos"]
    if (
        action["type"] != "ECMP"
        or type(count) is not int
        or not 1 <= count <= 16
        or buckets.keys() != {str(index) for index in range(count)}
        or any(type(port) is not int or port not in (2, 3) for port in buckets.values())
    ):
        raise ValueError(f"Sede {site}: los cubos ECMP deben ser consecutivos y apuntar a MPLS o VXLAN.")

    return policy


class Wan:
    def __init__(self, client, context):
        self.client = client
        self.context = context

    def entry(self, table_name, keys=(), *, action=None, params=None, priority=0):
        entry = api.TableEntry(self.client, self.context, table_name)
        if action is not None:
            entry(action=action)
            entry.action.set(**params)
        for field_id, value in enumerate(keys, start=1):
            entry.match[self.context.get_mf_name(table_name, field_id)] = str(value)
        entry.priority = priority
        return entry

    def preflight(self):
        # Resolve the optional table and action in the running program, and
        # confirm that the mandatory controller has installed its fallback.
        self.entry("ecmp_path")
        self.entry("wan_ctrl", action="ecmp", params={"n_caminos": "2"})
        fallback = self.entry("wan_ctrl", (1, "0&&&0", "0&&&0", "0.0.0.0/0"), priority=40000)
        if not any(item.priority == 40000 for item in fallback.read()):
            raise RuntimeError("Falta la regla base to-cpe. Ejecuta primero bin/deploy-all.")

    def remove_selectors(self):
        # The ecmp action is reserved for the optional policy. Any remaining
        # entries belong to this option, even after a policy update or retry.
        for entry in list(self.entry("wan_ctrl").read()):
            if entry.action is not None and entry.action.action_name.rsplit(".", 1)[-1] == "ecmp":
                entry.delete()

    def remove_buckets(self):
        for entry in list(self.entry("ecmp_path").read()):
            entry.delete()

    def add_buckets(self, policy):
        for bucket, port in policy["actions"][0]["cubos"].items():
            self.entry("ecmp_path", (bucket,), action="output", params={"port": str(port)}).insert()

    def add_selector(self, policy):
        match = policy["match"]
        self.entry(
            "wan_ctrl",
            (match["in_port"], "0&&&0", f'{match["eth_type"]}&&&65535', match["ipv4_dst"]),
            action="ecmp",
            params={"n_caminos": str(policy["actions"][0]["n_caminos"])},
            priority=policy["priority"],
        ).insert()


def configure(wans, policies):
    for wan in wans:
        wan.preflight()
    try:
        # Both selectors must be gone before changing either bucket table.
        for wan in wans:
            wan.remove_selectors()
        for wan in wans:
            wan.remove_buckets()
        if policies:
            for wan, policy in zip(wans, policies):
                wan.add_buckets(policy)
            for wan, policy in zip(wans, policies):
                wan.add_selector(policy)
    except Exception:
        # A partial write must not leave the sites selecting different paths.
        for site, wan in enumerate(wans, start=1):
            try:
                wan.remove_selectors()
            except Exception as error:
                print(f"No se pudo restaurar la política base en site{site}: {error}", file=sys.stderr)
        raise


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("operation", choices=("activar", "desactivar"))
    parser.add_argument("site1_port", type=int)
    parser.add_argument("site2_port", type=int)
    args = parser.parse_args()
    ports = (args.site1_port, args.site2_port)
    if ports[0] == ports[1] or any(not 1 <= port <= 65535 for port in ports):
        parser.error("Se requieren dos NodePorts distintos y válidos.")

    try:
        policies = None
        if args.operation == "activar":
            policies = [load_policy(1), load_policy(2)]
            if policies[0]["actions"] != policies[1]["actions"]:
                raise ValueError("Las dos sedes deben asignar los mismos puertos a los cubos ECMP.")

        with ExitStack() as stack:
            lock = stack.enter_context(open("/run/lock/sdnv-p4-balanceo.lock", "a"))
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
            wans = []
            for port in ports:
                client, context = api.setup(device_id=1, grpc_addr=f"127.0.0.1:{port}")
                stack.callback(api.teardown, client)
                wans.append(Wan(client, context))
            configure(wans, policies)
    except Exception as error:
        print(f"No se pudo {args.operation} el balanceo P4: {error}", file=sys.stderr)
        return 1

    print(f"Balanceo P4 {'activado' if policies else 'desactivado'} en ambas sedes.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
