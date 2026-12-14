#!/bin/bash
# Compila el programa P4 del switch de vnf-wan.
# Genera los ficheros que usa el controlador (no están en el repositorio):
#   control_wan.json      -> programa para BMv2
#   control_wan_p4rt.txt  -> descripción P4Runtime (tablas, acciones...)

set -e

cd "$(dirname "$0")"

p4c --target bmv2 --arch v1model --p4runtime-files control_wan_p4rt.txt control_wan.p4
