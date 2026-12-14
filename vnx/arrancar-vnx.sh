#!/bin/bash
# Arranca el escenario VNX: sedes remotas (h1, t1, r1, bcg1...) y voip-gw

set -e

# VNX busca los ficheros del escenario relativos a esta carpeta
cd "$(dirname "$0")"

sudo vnx -f sdedge_nfv_sedes.xml -t
