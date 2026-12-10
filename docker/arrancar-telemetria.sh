#!/usr/bin/env bash
set -euo pipefail

origen="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
destino="$HOME/telemetria-gnmi"

docker network inspect clab >/dev/null
mkdir -p -- "$destino"
destino="$(cd -- "$destino" && pwd -P)"

if [[ "$origen" != "$destino" ]]; then
    cp -R -- "$origen/." "$destino/"
fi

chmod a+rx "$destino/prometheus"
chmod a+r "$destino/prometheus/prometheus.yaml" "$destino/gnmic-subscription.yaml"

docker compose --project-directory "$destino" config --quiet
if [[ "$origen" != "$destino" ]]; then
    docker compose --project-directory "$origen" down
fi

docker compose --project-directory "$destino" up -d
docker compose --project-directory "$destino" ps
docker compose --project-directory "$destino" logs --tail=40 prometheus
