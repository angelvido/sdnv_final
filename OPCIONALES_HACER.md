# Partes opcionales: qué hay que hacer

Guía de trabajo del grupo G8 para las partes opcionales del reto final (1 punto extra como máximo).
Fuentes: diapositiva 8 de `6 Reto-final-2026-27-v2.pdf` y el apartado 6 de [doc/rdsv-final.md](doc/rdsv-final.md).

| # | Opcional | Esfuerzo | Ficheros que se tocan | ¿Arranca con `deploy-all`? |
|---|---|---|---|---|
| 1 | Grafana | Bajo | `grafana/` (nuevo) | No: se levanta después, a mano, con su script |
| 2 | Balanceo de carga con P4 | Medio-alto | `p4/`, `json/sdedgeN/` | Sí |
| 3 | Switch brgX (bcgX) de la sede controlado por OpenFlow desde un Ryu propio + QoS | Alto | `vnx/sdedge_nfv_sedes.xml`, `tf/` (nuevo `.tf` y script), `json/qos-bcg/` | Sí |

## Reglas para todas

- **No romper lo obligatorio.** Cada opcional debe poder desactivarse, o funcionar sin cambiar el comportamiento de lo mínimo. Probad siempre `bin/deploy-all` desde cero después de cada cambio.
- **Automatizado o documentado.** En el oral se arranca todo desde cero (§6.5). Lo opcional se arranca con `deploy-all`, o con un script propio cuyos comandos estén documentados (es el caso de Grafana).
- **Cada opcional en su propia rama** (`opcional/grafana`, `opcional/p4-balanceo`, `opcional/bcg-openflow`), con merge a la rama principal solo cuando funcione.
- **Preparad la demo de cada una**: qué comando se ejecuta y qué se debe ver. Está al final de cada apartado.
- **Recoged capturas para la memoria** mientras se prueba.

---

## 1. Grafana

### Objetivo
Representar en un dashboard de Grafana los datos de telemetría de isp1/isp2 que ya recoge Prometheus.

### Diseño
- Grafana va en **su propio `docker-compose.yaml`**, separado del stack de telemetría. **No se arranca con `deploy-all`**: se levanta después, cuando el escenario y la telemetría ya están funcionando.
- Va en una carpeta propia en la raíz del repo, **`grafana/`**, no dentro de `docker/`. Así `docker/arrancar-telemetria.sh`, que copia toda la carpeta `docker/`, no se lo lleva.
- El compose de Grafana se une a la red Docker **`clab`** como red externa, igual que el de telemetría. Así llega a Prometheus por su nombre (`http://prometheus:9090`).
- Para no configurar nada a mano en el examen se usa el **provisioning** de Grafana. Son ficheros que Grafana lee al arrancar y que crean:
  - el datasource de Prometheus;
  - el dashboard, guardado como JSON en el repo.

### Estructura de ficheros
```
grafana/
├── docker-compose.yaml
├── deploy-grafana
├── stop-grafana
├── provisioning/
│   ├── datasources/prometheus.yaml
│   └── dashboards/sdwan.yaml
└── dashboards/
    └── isp-telemetria.json        (exportado desde la UI)
```

### Pasos
1. **`grafana/docker-compose.yaml`:**
   ```yaml
   services:
     grafana:
       image: grafana/grafana:latest
       container_name: grafana
       ports:
         - 3000:3000
       environment:
         GF_SECURITY_ADMIN_USER: admin
         GF_SECURITY_ADMIN_PASSWORD: admin
         GF_AUTH_ANONYMOUS_ENABLED: "true"        # ver el dashboard sin login
         GF_AUTH_ANONYMOUS_ORG_ROLE: Viewer
       volumes:
         - ./provisioning/:/etc/grafana/provisioning/
         - ./dashboards/:/var/lib/grafana/dashboards/

   networks:
     default:
       name: clab
       external: true
   ```
   Sin `depends_on: prometheus`: está en otro compose. El script de arranque comprueba antes que Prometheus está levantado.
2. **Datasource** (`grafana/provisioning/datasources/prometheus.yaml`):
   ```yaml
   apiVersion: 1
   datasources:
     - name: Prometheus
       uid: prometheus            # uid fijo: el dashboard JSON lo referencia
       type: prometheus
       access: proxy
       url: http://prometheus:9090
       isDefault: true
   ```
3. **Proveedor de dashboards** (`grafana/provisioning/dashboards/sdwan.yaml`):
   ```yaml
   apiVersion: 1
   providers:
     - name: sdwan
       folder: SD-WAN
       type: file
       options:
         path: /var/lib/grafana/dashboards
   ```
4. **Scripts**, con la misma filosofía que los de la telemetría:
   - **`deploy-grafana`** hace lo siguiente:
     - `cd` a su carpeta;
     - comprueba que el contenedor `prometheus` está corriendo (`docker ps --filter name=prometheus`) y, si no, avisa de que antes hay que lanzar `deploy-all`;
     - copia `grafana/` fuera de `~/shared` (por ejemplo a `~/grafana-sdwan`) y da permisos de lectura con `chmod -R a+rX`. Se hace por el mismo motivo que en `arrancar-telemetria.sh`: Grafana corre con su propio usuario (uid 472) y tiene que poder leer los ficheros montados;
     - `docker compose up -d` desde esa copia;
     - muestra la URL: `http://localhost:3000`.
   - **`stop-grafana`**: `cd ~/grafana-sdwan` y `docker compose down`.
   - Si se para la telemetría (`destroy-all`) con Grafana levantado, la red `clab` no se puede borrar mientras Grafana siga conectado. Parad Grafana **antes** de `destroy-all`.
5. **Crear el dashboard en la UI** (`http://localhost:3000`, admin/admin):
   - Primero mirad en Prometheus (`http://localhost:9090`) **los nombres exactos de las métricas** que publica gNMIc. Deberían ser del tipo `interface_statistics_in_octets{source="...", interface_name="..."}`.
   - Paneles recomendados (tipo *Time series*, unidad `bits/sec`):
     - Tráfico de entrada por interfaz: `rate(interface_statistics_in_octets[30s]) * 8`
     - Tráfico de salida por interfaz: `rate(interface_statistics_out_octets[30s]) * 8`
     - Paquetes por segundo: `rate(interface_statistics_in_packets[30s])`
     - Leyenda: `{{source}} {{interface_name}}`
   - Usad **variables** de dashboard (`source` = isp1/isp2) para filtrar por router. Queda mejor en la demo.
   - Ventana de `rate()` de 30 s como mínimo: con muestras cada 5 s hace falta más de una muestra.
6. **Exportar el dashboard** (Share → Export → Save to file, *sin* marcar "Export for sharing externally") y guardarlo en `grafana/dashboards/isp-telemetria.json`. Comprobad que el datasource del JSON referencia `uid: prometheus`.
7. **Probar desde cero:** `bin/destroy-all`, `bin/deploy-all` y después `grafana/deploy-grafana`. El dashboard debe aparecer en la carpeta SD-WAN sin tocar nada.

### Demo
```bash
bin/deploy-all                   # escenario + telemetría (obligatorio)
grafana/deploy-grafana      # opcional, después
```
- Abrir el dashboard y generar tráfico: `ping -s 1000 -i 0.2 10.100.3.3` desde h1, o `iperf3` hacia s1.
- Se ve subir el tráfico en `ethernet-1/1` (ExtNet) y `ethernet-1/2` (Internet) de isp1.
- Con el opcional 2 se ve qué parte del tráfico entre sedes pasa por los ISP (la del túnel VXLAN) y qué parte no (la de MPLS).

### Riesgos
- Si el JSON del dashboard referencia un datasource por un uid distinto, los paneles salen con "Datasource not found". Fijad el uid como en el paso 2.
- Si se arranca Grafana antes que la telemetría, falla porque la red `clab` aún no existe.
- Puerto 3000 ocupado: cambiad el de la izquierda (`3001:3000`).

---

## 2. Balanceo de carga con P4

### Objetivo
Repartir el tráfico **entre sedes** entre los dos caminos posibles de la KNF:wan:
- **puerto 2** (`net1`, red MPLS);
- **puerto 3** (`cpewan`, túnel VXLAN por Internet a través de la cpe).

Ahora mismo todo el tráfico entre sedes va por un único camino, el de la cpe (regla `to-cpe.json`, prioridad 40000). Solo la subred de voz `.192/26` va por MPLS (`to-voip.json`).

### Diseño
**Balanceo por flujo (ECMP con hash)**, no por paquete:
- Se calcula un hash de la 5-tupla (IP origen, IP destino, protocolo, puerto origen, puerto destino).
- Según el resultado, el paquete sale por el puerto 2 o por el 3.
- Todos los paquetes de un mismo flujo siguen el mismo camino, así que no hay reordenación TCP.

Flujo en el switch:
```
wan_ctrl  --(acción ecmp: calcula hash -> meta.ecmp_select)-->  ecmp_path (exact)  --> output(2 | 3)
```

- La tabla `wan_ctrl` y sus reglas actuales **no cambian**. Solo se añade una acción y una tabla.
- Si el controlador no instala reglas `ecmp`, el comportamiento es el de siempre. El balanceo se activa o desactiva solo con los JSON.
- La regla de voz (`45002`, `.192/26` por MPLS) se mantiene con prioridad mayor que la de balanceo. La voz sigue siempre por MPLS.
- **Reparto con pesos (extra):** si `ecmp_path` tiene N cubos (hash módulo N), se pueden asignar más cubos a MPLS que al túnel, por ejemplo 3:1.

¿Por qué no hay bucles? En la KNF:wan, lo que entra por los puertos 2 o 3 solo sale hacia el puerto 1 (reglas `from-mpls.json` y `from-cpe.json`). El broadcast desde el puerto 1 va al grupo 8 = [2, 3] igual que ahora.

### Cambios en `p4/control_wan.p4`
1. **Cabecera L4 mínima** (solo puertos, válida para TCP y UDP):
   ```p4
   header l4_t {
       bit<16> srcPort;
       bit<16> dstPort;
   }
   struct metadata {
       bit<14> ecmp_select;
   }
   struct headers {
       ethernet_t ethernet;
       ipv4_t     ipv4;
       l4_t       l4;
   }
   ```
2. **Parser:** después de IPv4, si `protocol` es 6 (TCP) o 17 (UDP), `transition parse_l4` y `packet.extract(hdr.l4)`.
3. **Deparser:** añadir `packet.emit(hdr.l4);` después de `hdr.ipv4`.
   **Muy importante:** lo que se extrae y no se emite **se pierde del paquete**.
4. **Acción de hash** en `MyIngress`:
   ```p4
   action ecmp(bit<16> n_caminos) {
       hash(meta.ecmp_select, HashAlgorithm.crc16, (bit<1>)0,
            { hdr.ipv4.srcAddr, hdr.ipv4.dstAddr, hdr.ipv4.protocol,
              hdr.l4.srcPort, hdr.l4.dstPort },
            n_caminos);
   }
   ```
   `n_caminos` es el número de cubos (2 para 50/50, 4 para pesos 3:1...). Lo fija el controlador.
   Para ICMP, `hdr.l4` no es válida y sus campos valen 0, así que todo el ICMP de un par de IPs va por el mismo camino. Es correcto.
5. **Tabla nueva:**
   ```p4
   table ecmp_path {
       key = { meta.ecmp_select: exact; }
       actions = { output; drop; }
       size = 16;
       default_action = drop();
   }
   ```
6. **Añadir `ecmp` a las `actions` de `wan_ctrl`** y cambiar el `apply`:
   ```p4
   apply {
       switch (wan_ctrl.apply().action_run) {
           ecmp: { ecmp_path.apply(); }
       }
   }
   ```
7. Compilar con `p4/compilar-p4.sh` y revisar que no da errores ni warnings.

### Cambios en las reglas (`json/sdedgeN/`)
Nuevo fichero por sede, por ejemplo `json/sdedge1/balanceo.json`. El prefijo es el de la **otra** sede:
```json
{"priority": 44000, "match": {"in_port": 1, "ipv4_dst": "10.20.2.0/24", "eth_type": 2048},
 "actions": [{"type": "ECMP", "n_caminos": 2, "cubos": {"0": 2, "1": 3}}]}
```
- En `sdedge2` el prefijo es `10.20.1.0/24`.
- Prioridad 44000: por encima de `to-cpe` (40000) y por debajo de la de voz (45002).
- `cubos`: cubo del hash → puerto de salida. Para 3:1 hacia MPLS: `"n_caminos": 4, "cubos": {"0": 2, "1": 2, "2": 2, "3": 3}`.

### Cambios en `p4/controlador_wan.py`
1. Cargar **todos** los `.json` de `json/sdedgeN/`, no solo `to-voip.json`. Así basta con añadir o quitar `balanceo.json` para activar o desactivar.
2. En `create_rule`: si `actions[0]["type"] == "ECMP"`, guardar `type: "ecmp"`, `n_caminos` y `cubos`. Ahora mismo lee `actions[0]["port"]` y daría `KeyError`.
3. En el bucle de `table_add`:
   - acción `ecmp` en `wan_ctrl` con el parámetro `[str(n_caminos)]`;
   - una entrada en `ecmp_path` por cada cubo: `controller.table_add("ecmp_path", "output", [cubo], [puerto])`.
4. Añadir `controller.table_clear("ecmp_path")` junto al `table_clear` de `wan_ctrl`.

### Verificación y demo
- **Reglas cargadas:** `simple_switch_CLI` dentro del pod wan (la imagen `p4lang/behavioral-model` lo trae):
  ```bash
  kubectl -n rdsv exec -it vnf-wan-site1 -- simple_switch_CLI
  > table_dump wan_ctrl
  > table_dump ecmp_path
  ```
- **Reparto:** varios flujos de h1 a h2 (h2 = `10.20.2.2`, fuera de la `.192/26`):
  ```bash
  h2$ iperf3 -s
  h1$ iperf3 -c 10.20.2.2 -P 8 -t 30
  ```
  A la vez, en el pod wan de la sede 1:
  ```bash
  kubectl -n rdsv exec -it vnf-wan-site1 -- tcpdump -ni net1   -c 50 tcp   # camino MPLS
  kubectl -n rdsv exec -it vnf-wan-site1 -- tcpdump -ni cpewan -c 50 tcp   # camino túnel
  ```
  Deben verse flujos (puertos distintos) por los dos caminos.
- **Más visual (recomendado):** añadir un `counter(4, CounterType.packets_and_bytes)` indexado por `egress_spec` en `MyEgress` y leerlo con `counter_read` en `simple_switch_CLI`. Así se ve el porcentaje que sale por cada puerto.
- **Con Grafana (opcional 1):** el tráfico que va por el túnel pasa por isp1/isp2 y aparece en el dashboard; el de MPLS no.
- **Comprobar que no se rompe nada:** pings a voip-gw (`10.20.0.254`), a t2 (`.200`, por MPLS) e Internet desde h1.

### Riesgos
- Olvidar `emit(hdr.l4)` corrompe todo el tráfico TCP/UDP.
- Las prioridades mal puestas pueden mandar la voz al túnel. Comprobad con `table_dump`.
- Ojo con el reparto en una demo con un solo flujo: siempre va por un único camino. Usad `-P 8` o varios puertos.

---

## 3. Switch brgX (bcgX) de la sede controlado por OpenFlow + QoS de subida

### Objetivo
Diapositiva 8: *"Sustituir el switch de brgX de la sede por un conmutador controlado por OpenFlow desde un Ryu en la central local, incluyendo la gestión de la calidad de servicio para limitar el ancho de banda de subida desde la red residencial."*

En nuestro escenario, ese equipo es el **bcg1/bcg2** de VNX. Tiene dos bridges OVS:
- `brwan`: eth1 + vxlan1, tráfico corporativo;
- `brint`: eth2 + vxlan2, tráfico a Internet.

Ahora son bridges normales, sin controlador.

### Diseño
- **Un Ryu propio para cada bcg**, independiente del de la KNF:access. Es un **pod nuevo en la central local** (MicroK8s), uno por sede, desplegado con Terraform: `ctrl-bcg-site1` y `ctrl-bcg-site2`.
- El pod se conecta a la **AccessNet de su sede** con Multus, igual que access (`accessnet1` / `accessnet2`). Se le da una IP libre de esa red:

  | Equipo | IP en AccessNetN |
  |---|---|
  | bcgN (VNX) | `10.255.0.2` |
  | KNF:access | `10.255.0.1` |
  | **Ryu del bcg (nuevo)** | **`10.255.0.3`** |

  Así el bcg alcanza a su controlador directamente por la red de acceso. Las dos sedes usan las mismas IPs, pero en AccessNets distintas, así que no hay conflicto.
- Imagen: se puede reutilizar **`jorgemagonzalez/vnf-qos`**, que ya trae Ryu y `qos_simple_switch_13.py`. Al pod solo le cambia el comando de arranque.
  `qos_simple_switch_13.py` separa la tabla de MACs por dpid (`mac_to_port[dpid]`) y no tiene ningún dpid fijado, así que sirve sin cambios.
- Aplicaciones Ryu: `qos_simple_switch_13.py` + `ryu.app.rest_qos` + `ryu.app.rest_conf_switch` + `ryu.app.ofctl_rest`, las mismas que en access.
- API REST accesible desde la VM con un **NodePort propio**: `31882` (site1) y `31883` (site2). Access ya usa 31880/31881.
- **QoS:** cola `linux-htb` en el puerto `vxlan2` del `brint` del bcg, que es la salida de la sede hacia la central (subida). El Ryu la crea a través de la OVSDB del bcg (`tcp:10.255.0.2:6632`).
  Hay que elegir un límite que se distinga del de la QoS obligatoria (7.5 Mbps en `axscpe`), por ejemplo **5 Mbps**. Si no, el efecto queda tapado.
- Con un controlador separado, el Ryu de access y su script (`ryu-qos.sh`) **no cambian**.

### Pasos

#### 3.1 Terraform: nuevo pod Ryu por sede
Nuevo fichero, por ejemplo `tf/ctrl-bcg.tf`, con un `for_each` sobre `var.sdedge_sites`, como los demás:
- **Pod `ctrl-bcg-${each.key}`:**
  - Anotación Multus:
    ```hcl
    "k8s.v1.cni.cncf.io/networks" = jsonencode([{
      name      = "accessnet${each.value.netnum}"
      interface = "net${each.value.netnum}"
    }])
    ```
  - Comando de arranque:
    ```sh
    ifconfig net${each.value.netnum} 10.255.0.3/24
    exec ryu-manager /ryu-app/qos_simple_switch_13.py ryu.app.rest_qos \
         ryu.app.rest_conf_switch ryu.app.ofctl_rest
    ```
  - `privileged = true`, como access, para poder configurar la interfaz.
- **Service NodePort `ctrl-bcg-${each.key}-service`:** puerto `8080` → `node_port = each.key == "site1" ? 31882 : 31883`, con nombre `ryu-rest`.
- La IP `10.255.0.3` se puede escribir en el `.tf` directamente o, mejor, añadirla como `ctrlbcgip` en `dev2.tfvars` y en `variables.tf`, junto a `vnftunip` y `custunip`.
- `tf/desplegar-knfs.sh` no cambia: Terraform aplica todos los `.tf` de la carpeta.

#### 3.2 VNX: el bcg se conecta a su controlador
En `vnx/sdedge_nfv_sedes.xml`, al final del `exec on_boot` de **bcg1 y bcg2**:
```sh
ovs-vsctl set bridge brint protocols=OpenFlow13
ovs-vsctl set bridge brint other-config:datapath-id=0000000000000001
ovs-vsctl set-fail-mode brint secure
ovs-vsctl set-controller brint tcp:10.255.0.3:6633
ovs-vsctl set-manager ptcp:6632
```
- Como el controlador es solo suyo, el dpid puede ser `...01`.
- `fail-mode secure`: sin controlador, el bridge no reenvía nada. Demuestra que lo controla Ryu.
- VNX arranca antes que Terraform. Mientras no exista el pod Ryu, la sede no tiene salida a Internet, pero OVS reintenta solo y se conecta cuando aparece el pod.
- Si se quiere controlar también `brwan`, son las mismas líneas con `brwan` y dpid `...02`.

#### 3.3 Script de QoS del bcg: `tf/ryu-qos-bcg.sh`
Un script nuevo, con la misma estructura que `ryu-qos.sh`. Por cada sede:
1. Esperar a que el pod `ctrl-bcg-siteN` esté `Ready` (`kubectl wait`).
2. Obtener el NodePort del service (31882 / 31883).
3. Esperar a que el bcg aparezca como datapath: `curl .../stats/switches` devuelve `[1]`.
4. Indicar a Ryu dónde está la OVSDB del bcg:
   ```bash
   curl -X PUT http://127.0.0.1:$NODEPORT/v1.0/conf/switches/0000000000000001/ovsdb_addr \
        -d '"tcp:10.255.0.2:6632"'
   ```
5. Crear la cola:
   ```bash
   curl -X POST http://127.0.0.1:$NODEPORT/qos/queue/0000000000000001 \
        -d @../json/qos-bcg/queue.json
   ```
   Con `json/qos-bcg/queue.json`:
   ```json
   {"port_name": "vxlan2", "type": "linux-htb", "max_rate": "5000000",
    "queues": [{"max_rate": "5000000"}]}
   ```
6. Mismo tratamiento de errores que en `ryu-qos.sh` (código HTTP y `failure` en la respuesta).

Para que se ejecute solo, se añade un tercer `local-exec` en `tf/post-deployment.tf.p4_bmv2`:
```hcl
provisioner "local-exec" {
  command = "bash ryu-qos-bcg.sh"
}
```
Hay que añadir los pods y services `ctrl_bcg` al `depends_on` del `null_resource`.

#### 3.4 Comprobar la conectividad
Con el bcg controlado por `qos_simple_switch_13`, el tráfico debe seguir funcionando igual: h1 → Internet, h1 → h2, voz.

### Verificación y demo
```bash
# El bcg está conectado a su controlador (is_connected: true, a 10.255.0.3)
sudo lxc-attach -n bcg1 -- ovs-vsctl show

# El Ryu del bcg ve su datapath y sus flujos
curl -s http://localhost:31882/stats/switches        # [1]
curl -s http://localhost:31882/stats/flow/1

# Cola creada en el bcg
curl -s http://localhost:31882/qos/queue/0000000000000001
sudo lxc-attach -n bcg1 -- ovs-vsctl list qos

# Límite de subida: iperf3 desde h1 hacia Internet
h1$ iperf3 -c 10.100.3.3 -t 20     # s1; debe quedarse en ~5 Mbps
```
- **Demostración de control:** borrar el pod Ryu (`kubectl -n rdsv delete pod ctrl-bcg-site1`) o hacer `ovs-vsctl del-controller brint` en el bcg. Se ve que se corta el tráfico a Internet de la sede (`fail-mode secure`).
- Comparar el `iperf3` con y sin la cola (`DELETE` de la cola por REST) para ver el efecto.
- Mostrar que son controladores distintos: `curl localhost:31880/stats/switches` (Ryu de access) y `curl localhost:31882/stats/switches` (Ryu del bcg).

### Riesgos
- Si el Ryu no arranca o tarda, la sede no tiene Internet (`secure`). Para depurar, temporalmente `set-fail-mode brint standalone`.
- Comprobad que `10.255.0.3` está libre en la AccessNet: `ping` desde bcg1 antes de desplegar.
- `s1` (network-multitool) debe tener `iperf3 -s` corriendo. Si no, usad otro destino con iperf3.
- Al ser un pod que solo existe con el opcional, `destroy-all` lo quita con el resto (`terraform destroy`) sin cambios.

---

## Orden recomendado

1. **Grafana**: rápida, no toca nada de lo que funciona y sirve después para la demo del balanceo.
2. **bcgX con OpenFlow**: reutiliza la imagen de Ryu y la estructura de `ryu-qos.sh`. El cambio es un pod nuevo y unas líneas en el XML de VNX.
3. **Balanceo con P4**: es la que más toca el código que ya funciona (P4 y controlador). Hacedla en su rama y solo hacéis merge cuando pase todas las pruebas de conectividad.
