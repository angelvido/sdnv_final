#!/bin/bash

# Arranca el stack de telemetría (gNMIc, Kafka y Prometheus).

set -e    # parar en cuanto falle cualquier comando

# Establecer la ruta de origen y la de destino fuera del shared
ORIGEN="$(cd "$(dirname "$0")" && pwd)"
DESTINO="$HOME/telemetria-gnmi"

# Comprobar que el escenario de Containerlab está levantado y tiene la red clab
docker network inspect clab > /dev/null

# Copiar el contenido de la carpeta docker del repo en DESTINO

if [ "$ORIGEN" != "$DESTINO" ]; then
    mkdir -p "$DESTINO"
    cp -r "$ORIGEN/." "$DESTINO/"
fi

# Dar permisos de lectura y escritura
chmod -R a+rX "$DESTINO"

# Levantar el stack desde DESTINO
cd "$DESTINO"
docker compose up -d
docker compose ps

# Abrir Prometheus en Firefox
firefox http://localhost:9090 > /dev/null 2>&1 &
