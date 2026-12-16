#!/bin/bash
# QoS de subida en los bcg (opcional): limita lo que sale de la sede hacia
# Internet creando una cola en el puerto vxlan2 del bridge brint de cada bcg.
# La configura el Ryu de cada sede (pods vnf-ryu-site1/2). Lo llama vnx/deploy-ryu-bcg
# después de conectar los bcg a su Ryu (conf-ryu).

set -e

cd "$(dirname "$0")"

for N in 1 2; do
  NODEPORT=$(kubectl -n rdsv get svc "vnf-ryu-site${N}-service" \
    -o jsonpath='{.spec.ports[?(@.name=="ryu-rest")].nodePort}')
  RYU="http://127.0.0.1:${NODEPORT}"

  # Esperar a que el brint del bcg (dpid 1) se conecte a su Ryu
  until curl -s "${RYU}/stats/switches" | grep -qw 1; do
    echo "...Esperando a que bcg${N} se conecte a su Ryu..."
    sleep 2
  done

  # Decirle a Ryu dónde está la OVSDB del bcg y crear la cola en vxlan2 (subida)
  curl -s -X PUT "${RYU}/v1.0/conf/switches/0000000000000001/ovsdb_addr" -d '"tcp:10.255.0.2:6632"'
  sleep 2
  curl -s -X POST "${RYU}/qos/queue/0000000000000001" -d @../json/qos-bcg/queue.json
  echo
  echo "QoS de subida configurada en bcg${N}"
done
