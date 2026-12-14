#!/usr/bin/env bash
set -euo pipefail

################  Resolver cliente K8s ########################
if command -v kubectl >/dev/null 2>&1; then
  KCTL="kubectl"
elif command -v microk8s >/dev/null 2>&1; then
  KCTL="sudo microk8s kubectl"
else
  echo "  No se encontró ni kubectl ni microk8s" >&2; exit 1
fi
echo "  Cliente K8s = $KCTL"

JSON_DIR="../json"
NAMESPACE="rdsv" 

################  Detectar sites sdedgeN ######################
mapfile -t EDGE_DIRS < <(find "$JSON_DIR" -maxdepth 1 -type d -name 'sdedge*' | sort)
[[ ${#EDGE_DIRS[@]} -gt 0 ]] || { echo "  No se encontraron sdedge*"; exit 1; }

echo "Sites detectados: ${EDGE_DIRS[*]##*/}"

################  Bucle principal por site ####################
for EDGE_DIR in "${EDGE_DIRS[@]}"; do
  NETNUM=$(basename "$EDGE_DIR" | sed 's/^sdedge//')   # 1, 2, …
  SITE="site${NETNUM}"                                 # site1, site2, …
  APP_LABEL="vnf-access-${SITE}"                          # label del Pod
  SVC="vnf-access-${SITE}-service"                        # Service (8080)

  ######## 1) Esperar a que el Pod Ryu esté Ready ############
  echo "...Esperando Pod Ryu (${APP_LABEL})..."
  $KCTL wait --for=condition=ready pod -l "k8s-app=${APP_LABEL}" \
    -n "$NAMESPACE" --timeout=120s

  ######## 2) Acceso por NodePort #########
  NODEPORT="$($KCTL get svc -n "$NAMESPACE" "$SVC" \
    -o jsonpath='{.spec.ports[?(@.name=="ryu-rest")].nodePort}')"
  [[ -n "$NODEPORT" ]] || { echo "  No se pudo obtener NodePort de $SVC"; exit 1; }

  # URLS A USAR
  RYU_ROOT="http://127.0.0.1:${NODEPORT}/"
  OVSDB_URL="${RYU_ROOT}v1.0/conf/switches/0000000000000001/ovsdb_addr"
  QOS_BASE="${RYU_ROOT}qos/"
  QUEUE_URL="${QOS_BASE}queue/0000000000000001"
  RULES_URL="${QOS_BASE}rules/0000000000000001"

  ######## 3) Esperar datapath 1 en Ryu ######################
  for i in {1..12}; do
    curl -sf "${RYU_ROOT}stats/switches" | grep -q '\[1\]' && break
    echo "   Esperando datapath… ($i/12)"; sleep 2
  done

  ######## 4) Configuración QoS ###############################
  code=$(curl -X PUT "$OVSDB_URL" -d '"tcp:127.0.0.1:6632"' -s -o /dev/null -w '%{http_code}')

  if [[ ! "$code" =~ ^2[0-9][0-9]$ ]]; then
    echo "  Error HTTP $code al indicar al controlador Ryu donde está la OVSDB en $SITE; abortando"; exit 1
  fi

  sleep 2

  resp=$(curl -X POST "$QUEUE_URL" -d @../json/qos/queue.json -s -w '\n%{http_code}')
  code=$(echo "$resp" | tail -n 1)
  body=$(echo "$resp" | sed '$d')

  if [[ ! "$code" =~ ^2[0-9][0-9]$ || "$body" == *failure* ]]; then
    echo "  Error al crear la cola en $SITE (HTTP $code); abortando"
    echo "  Respuesta de Ryu: $body"; exit 1
  fi

  resp=$(curl -X POST "$RULES_URL" -d @../json/qos/rules.json -s -w '\n%{http_code}')
  code=$(echo "$resp" | tail -n 1)
  body=$(echo "$resp" | sed '$d')

  if [[ ! "$code" =~ ^2[0-9][0-9]$ || "$body" == *failure* ]]; then
    echo "  Error al crear las reglas en $SITE (HTTP $code); abortando"
    echo "  Respuesta de Ryu: $body"; exit 1
  fi

  echo "Configuración QoS realizada con exito en ${SITE}"
done

echo -e "\n  Todas las configuraciones QoS se han realizado con exito"

exit 0




