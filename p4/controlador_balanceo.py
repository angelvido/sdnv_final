from p4utils.utils.sswitch_p4runtime_API import SimpleSwitchP4RuntimeAPI
import os
import json
import sys

# Controlador del balanceo de carga (opcional). Es igual que controlador_wan.py,
# pero carga el programa control_wan_balanceo y añade las reglas de balanceo.json

if len(sys.argv) == 3:

    try:

        n_site = int(sys.argv[1])

    except:

        print("<n_site> debe ser un número")
        sys.exit(1)

    try:

        site_nodeport = int(sys.argv[2])

    except:

        print("<site_nodeport> debe ser un número de puerto")
        sys.exit(1)

else:

    print("Se deben incluir 2 arguments. Uso correcto:\n" \
    "python controlador_balanceo.py <n_site> <site_nodeport>\n" \
    "Siendo <n_site> el número del site a configurar y <site_nodeport> el puerto del servicio NodePort del vnf-wan")
    sys.exit(1)

DIR_SCRIPT = os.path.dirname(os.path.abspath(__file__))
PATH_JSON = os.path.abspath(os.path.join(DIR_SCRIPT, "..", "json"))
SITES_DATA = {

    "n_site": n_site,
    "dir_name": f"sdedge{str(n_site)}",
    "nodeport": site_nodeport

}

print(f"Looking for P4 rules on {PATH_JSON}")

def create_rule(json_dic):

    rule = {

        "priority": json_dic["priority"],
        "match": {

            "in_port": str(json_dic["match"].get("in_port")),
            "dl_dst": json_dic["match"].get("dl_dst", "0&&&0"),
            "ipv4_dst": json_dic["match"].get("ipv4_dst", "0.0.0.0/0"),
            "eth_type": str(json_dic["match"].get("eth_type", "0&&&0")),
            "ecmp_select": str(json_dic["match"].get("ecmp_select", "0&&&0"))

        },
        "action": {

            "type": "flood" if json_dic["actions"][0]["port"] == "FLOOD" else "output",
            "port": None if json_dic["actions"][0]["port"] == "FLOOD" else str(json_dic["actions"][0]["port"])

        }

    }

    return rule

def load_rules(data):

    global PATH_JSON

    rules = []

    if os.path.isdir(os.path.join(PATH_JSON, data["dir_name"])) and \
    os.path.isfile(os.path.join(PATH_JSON, data["dir_name"], "to-voip.json")):

        json_dic = dict()

        with open(os.path.join(PATH_JSON, data["dir_name"], "to-voip.json")) as f:

            json_dic = json.load(f)

        rules.append(create_rule(json_dic))



    else:

        print(f"No existe la configuración específica de site{data['n_site']}.\n *** No se va a configurar ninguna regla ***")
        sys.exit(1)

    # Reglas de balanceo: balanceo.json contiene una lista (una regla por cubo del hash)
    if os.path.isfile(os.path.join(PATH_JSON, data["dir_name"], "balanceo.json")):

        json_list = list()

        with open(os.path.join(PATH_JSON, data["dir_name"], "balanceo.json")) as f:

            json_list = json.load(f)

        for json_dic in json_list:

            rules.append(create_rule(json_dic))

    else:

        print(f"No existe la configuración de balanceo de site{data['n_site']}.\n *** No se va a configurar ninguna regla ***")
        sys.exit(1)

    for json_file in os.listdir(PATH_JSON):

        if os.path.isfile(os.path.join(PATH_JSON, json_file)) and json_file.endswith(".json"):

            json_dic = dict()

            with open(os.path.join(PATH_JSON, json_file)) as f:

                json_dic = json.load(f)

            rules.append(create_rule(json_dic))

    return rules


p4_rules = load_rules(SITES_DATA)

controller = SimpleSwitchP4RuntimeAPI(device_id=1, grpc_port=SITES_DATA["nodeport"],
                                      p4rt_path=os.path.join(DIR_SCRIPT, "control_wan_balanceo_p4rt.txt"),
                                      json_path=os.path.join(DIR_SCRIPT, "control_wan_balanceo.json"))

controller.reset_state()
controller.table_clear("wan_ctrl")

controller.table_set_default("wan_ctrl", "drop")

controller.mc_mgrp_create(8, [2, 3])

for rule_dict in p4_rules:

    controller.table_add("wan_ctrl", rule_dict["action"]["type"],
                         [rule_dict["match"]["in_port"], rule_dict["match"]["dl_dst"],
                          rule_dict["match"]["eth_type"], rule_dict["match"]["ipv4_dst"],
                          rule_dict["match"]["ecmp_select"]],
                          [rule_dict["action"]["port"]] if rule_dict["action"]["type"] == "output" else [],
                          prio=rule_dict["priority"])
