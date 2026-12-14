#!/bin/bash
# Para y elimina el stack de telemetría (gNMIc, Kafka y Prometheus).
# Se ejecuta desde la copia que hace arrancar-telemetria.sh fuera de ~/shared

cd "$HOME/telemetria-gnmi"

docker compose down
