#!/bin/bash
# Destruye el escenario VNX: sedes remotas y voip-gw

cd "$(dirname "$0")"

sudo vnx -f sdedge_nfv_sedes.xml --destroy
