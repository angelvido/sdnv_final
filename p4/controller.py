"""Load the BMv2 WAN pipeline and the selected site's P3.2 rules."""

import argparse
import ipaddress
import json
from pathlib import Path

import p4runtime_sh.shell as p4rt


FLOW_DIR = Path(__file__).resolve().parents[1] / "json"
COMMON_FLOWS = (
    "from-cpe.json",
    "to-cpe.json",
    "broadcast-from-axs.json",
    "from-mpls.json",
    "to-voip-gw.json",
)
SITE_DIRS = {"site1": "sdedge1", "site2": "sdedge2"}
FLOOD_GROUP = 1
WAN_PORTS = {1, 2, 3}


def load_flow(path):
    rule = json.loads(path.read_text(encoding="utf-8"))
    match = rule["match"]
    priority = rule["priority"]
    (action,) = rule["actions"]
    ingress = match["in_port"]
    egress = action["port"]

    if match.keys() - {"in_port", "dl_dst", "eth_type", "ipv4_dst"}:
        raise ValueError(f"{path}: campo de coincidencia sin traducción P4")
    if action["type"] != "OUTPUT" or ingress not in WAN_PORTS:
        raise ValueError(f"{path}: acción o puerto de entrada no admitido")
    if egress not in WAN_PORTS and (egress != "FLOOD" or ingress != 1):
        raise ValueError(f"{path}: puerto de salida no admitido")

    fields = {"in_port": str(ingress)}
    if "dl_dst" in match:
        fields["dst_mac"] = f'{match["dl_dst"]}&&&ff:ff:ff:ff:ff:ff'
    if "eth_type" in match:
        if match["eth_type"] != 0x0800:
            raise ValueError(f"{path}: solo se admite el EtherType IPv4 como condición")
        fields["is_ipv4"] = "1&&&1"
    if "ipv4_dst" in match:
        if "is_ipv4" not in fields:
            raise ValueError(f"{path}: ipv4_dst requiere el EtherType IPv4")
        prefix = ipaddress.IPv4Network(match["ipv4_dst"])
        if prefix.prefixlen:
            fields["ipv4_dst"] = f"{prefix.network_address}&&&{prefix.netmask}"

    return priority, fields, egress


def install_flows(flows):
    # FLOOD desde access replica a MPLS y CPE, excluyendo el puerto de entrada.
    group = p4rt.MulticastGroupEntry(FLOOD_GROUP).add(2, 1).add(3, 1)
    if any(entry.group_id == FLOOD_GROUP for entry in p4rt.MulticastGroupEntry().read()):
        group.modify()
    else:
        group.insert()

    for priority, fields, egress in flows:
        action = "flood" if egress == "FLOOD" else "forward"
        entry = p4rt.TableEntry("wan_policy")(action=action)
        entry.priority = priority
        for field, value in fields.items():
            entry.match[field] = value

        if egress == "FLOOD":
            entry.action["group"] = str(FLOOD_GROUP)
        else:
            entry.action["port"] = str(egress)
        entry.insert()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--site", required=True, choices=SITE_DIRS)
    parser.add_argument("--address", default="127.0.0.1:9559", help="Dirección P4Runtime")
    parser.add_argument("--device-id", type=int, default=0)
    parser.add_argument("--p4info", required=True, type=Path)
    parser.add_argument("--pipeline", required=True, type=Path, help="JSON de BMv2")
    args = parser.parse_args()

    paths = [FLOW_DIR / name for name in COMMON_FLOWS]
    paths.append(FLOW_DIR / SITE_DIRS[args.site] / "to-voip.json")
    try:
        flows = [load_flow(path) for path in paths]
        for path in (args.p4info, args.pipeline):
            if not path.is_file():
                raise FileNotFoundError(path)
    except (OSError, KeyError, TypeError, ValueError) as error:
        parser.error(str(error))

    p4rt.setup(
        device_id=args.device_id,
        grpc_addr=args.address,
        election_id=(0, 1),
        config=p4rt.FwdPipeConfig(str(args.p4info), str(args.pipeline)),
    )
    try:
        install_flows(flows)
    finally:
        p4rt.teardown()

    print(f"{args.site}: {len(flows)} reglas WAN instaladas en {args.address}")


if __name__ == "__main__":
    main()
