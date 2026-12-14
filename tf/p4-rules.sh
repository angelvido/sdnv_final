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

################  Configuración ###############################
JSON_DIR="../json"  # carpeta con los .json
NAMESPACE="rdsv"    # namespace de los Pods
CONTROLLER_PATH="../p4/controlador_wan.py"

################  Detectar sites sdedgeN ######################
mapfile -t EDGE_DIRS < <(find "$JSON_DIR" -maxdepth 1 -type d -name 'sdedge*' | sort)
[[ ${#EDGE_DIRS[@]} -gt 0 ]] || { echo "  No se encontraron sdedge*"; exit 1; }

echo "Sites detectados: ${EDGE_DIRS[*]##*/}"

################  Bucle principal por site ####################
for EDGE_DIR in "${EDGE_DIRS[@]}"; do
  NETNUM=$(basename "$EDGE_DIR" | sed 's/^sdedge//')   # 1, 2, …
  SITE="site${NETNUM}"                                 # site1, site2, …
  APP_LABEL="vnf-wan-${SITE}"                          # label del Pod
  SVC="vnf-wan-${SITE}-service"                        # Service (9559)
  echo -e "\n═══════════════  Cargando reglas en ${SITE}  ═══════════════"

  ######## 1) Esperar a que el Pod BMv2 esté listo ############
  echo "...Esperando Pod BMv2 (${APP_LABEL})..."
  $KCTL wait --for=condition=ready pod -l "k8s-app=${APP_LABEL}" \
      -n "$NAMESPACE" --timeout=120s

  ######## 2) Acceso por NodePort #########
  NODEPORT="$($KCTL get svc -n "$NAMESPACE" "$SVC" \
    -o jsonpath='{.spec.ports[?(@.name=="p4runtime")].nodePort}')"
  [[ -n "$NODEPORT" ]] || { echo "  No se pudo obtener NodePort de $SVC"; exit 1; }

  ######## 3) Esperar a que switch BMv2 escuche en NodePort ######################
  CONECTADO=0
  for i in {1..12}; do
    if timeout 1 bash -c "</dev/tcp/127.0.0.1/$NODEPORT" 2>/dev/null; then
      CONECTADO=1
      break
    fi
    echo "   Esperando switch BMv2 en el puerto $NODEPORT… ($i/12)"
    sleep "$i"
  done

  if [[ $CONECTADO -eq 0 ]]; then
    echo "  El switch BMv2 de ${SITE} no responde en el puerto $NODEPORT"
    exit 1
  fi

  ######## 4) Lanzar controlador para introducir tablas en switch BMv2 ########
  sudo python "$CONTROLLER_PATH" "$NETNUM" "$NODEPORT"

done

echo -e "\n  Todas las reglas SDN se han inyectado con éxito"

exit 0
