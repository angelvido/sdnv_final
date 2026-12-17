# Comandos de comprobación y pruebas (G8)

Todos los comandos se ejecutan desde la raíz del repositorio en la VM.

| Prefijo | Dónde | Cómo entrar |
|---|---|---|
| `$` | VM | — |
| `h1$`, `h2$`, `bcg1$`… | Equipo VNX | `sudo lxc-attach -n h1` |
| `wan1$`, `access1$`, `cpe1$` | Pod de la KNF (sede 1) | `kubectl -n rdsv exec -it vnf-wan-site1 -- bash` |

<details>
<summary><b>0. Escenario completo</b></summary>

```bash
$ kubectl -n rdsv get pods                  # KNFs access/cpe/wan de las dos sedes en Running
$ docker ps --format '{{.Names}}'           # contenedores de Containerlab y de telemetría levantados
```

</details>

<details>
<summary><b>1. Escenario base y conectividad IPv4</b></summary>

```bash
h1$ ping -c 3 10.20.1.200                   # LAN local (t1)
h1$ ping -c 3 10.20.2.2                     # otra sede (h2)
h1$ ping -c 3 10.20.2.200                   # teléfono de la otra sede (t2)
h1$ ping -c 3 10.20.0.254                   # voip-gw
h1$ ping -c 3 10.100.3.3                    # s1 en Internet
h1$ ping -c 3 8.8.8.8                       # Internet real (NAT en la cpe)
h2$ iperf3 -s                               # servidor iperf3 en h2
h1$ iperf3 -c 10.20.2.2 -t 5                # prueba TCP entre sedes
h1$ iperf3 -c 10.20.2.2 -u -b 5M -t 5       # prueba UDP entre sedes
h1$ ethtool -k eth1 | grep tx-checksumming  # checksum offload desactivado (off)
```

</details>

<details>
<summary><b>2. Configuración de isp1 e isp2 con gNMI</b></summary>

```bash
$ sudo gnmic -a clab-sdedge-nfv-internet-isp1:57400 -u admin -p 'NokiaSrl1!' --skip-verify -e json_ietf \
    get --path "/interface[name=ethernet-1/1]/subinterface[index=0]/ipv4/address"
                                            # IP de la interfaz leída por gNMI
$ sudo gnmic -a clab-sdedge-nfv-internet-isp1:57400 -u admin -p 'NokiaSrl1!' --skip-verify -e json_ietf \
    get --path "/network-instance[name=default]/static-routes"
                                            # ruta estática leída por gNMI
$ docker exec -it clab-sdedge-nfv-internet-isp1 sr_cli "show interface brief"
                                            # estado de las interfaces en la CLI
$ docker exec -it clab-sdedge-nfv-internet-isp1 sr_cli "show network-instance default route-table ipv4-unicast summary"
                                            # tabla de rutas en la CLI
cpe1$ ping -c 3 10.100.2.1                  # alcance de la cpe de la otra sede (isp1 <-> isp2)
```

Lo mismo con `isp2`.

</details>

<details>
<summary><b>3. Telemetría: gNMIc, Prometheus y Kafka</b></summary>

```bash
$ docker ps --format '{{.Names}}: {{.Status}}' | grep -E 'gnmic|kafka|zookeeper|consul|prometheus'
                                            # contenedores de telemetría levantados
$ docker logs gnmic --tail 20               # gNMIc sin errores de conexión a los isp
$ docker exec -it kafka kafka-console-consumer.sh --bootstrap-server kafka:9092 --topic traffic-stats
                                            # notificaciones periódicas (cada 5 s)
$ docker exec -it kafka kafka-console-consumer.sh --bootstrap-server kafka:9092 --topic interface-status
                                            # notificaciones por cambio de estado
$ sudo gnmic -a clab-sdedge-nfv-internet-isp1:57400 -u admin -p 'NokiaSrl1!' --skip-verify \
    set --update-path "/interface[name=ethernet-1/3]/admin-state" --update-value disable
                                            # provoca un cambio (aparece en interface-status)
$ sudo gnmic -a clab-sdedge-nfv-internet-isp1:57400 -u admin -p 'NokiaSrl1!' --skip-verify \
    set --update-path "/interface[name=ethernet-1/3]/admin-state" --update-value enable
                                            # deja la interfaz como estaba
h1$ ping -s 1000 -i 0.2 10.100.3.3          # genera tráfico para ver las gráficas
```

En Prometheus (`http://localhost:9090`):

```
rate(srl_nokia_interfaces_interface_statistics_in_octets{source="isp1"}[30s]) * 8    # bitrate de entrada de isp1
rate(srl_nokia_interfaces_interface_statistics_out_octets{source="isp2"}[30s]) * 8   # bitrate de salida de isp2
```

*Status → Targets*: el target `gnmic` debe estar en **UP**.

</details>

<details>
<summary><b>4. KNF:wan con BMv2 y P4</b></summary>

```bash
$ kubectl -n rdsv get pod vnf-wan-site1 -o jsonpath='{.spec.containers[0].image}'; echo
                                            # imagen propia del grupo
wan1$ cat /README.txt                       # nombres del grupo en la imagen
wan1$ simple_switch_CLI                     # CLI del switch BMv2
> table_dump wan_ctrl                       # reglas cargadas por el controlador P4
> mc_dump                                   # grupo multicast 8 (puertos 2 y 3)
wan1$ tcpdump -nn -i net1 icmp              # tráfico que sale por MPLS
wan1$ tcpdump -nn -i cpewan icmp            # tráfico que sale por la cpe (VXLAN)
```

| Ping desde h1 | Sale por |
|---|---|
| `10.20.2.2` (h2) | `cpewan` |
| `10.20.2.200` (t2) | `net1` |
| `10.20.0.254` (voip-gw) | `net1` |

</details>

<details>
<summary><b>5. brint con OpenFlow y QoS con Ryu</b></summary>

```bash
access1$ ovs-vsctl show                     # brint conectado a Ryu (is_connected: true)
$ curl -s localhost:31880/stats/switches    # switches registrados en Ryu
$ curl -s localhost:31880/stats/flow/1      # flujos instalados por Ryu
$ curl -s localhost:31880/qos/queue/0000000000000001   # colas: max 7,5 Mbps y mín. 3,4 Mbps
$ curl -s localhost:31880/qos/rules/0000000000000001   # regla UDP 5005 -> cola 1
access1$ ovs-vsctl list qos                 # QoS creada en OVS
access1$ ovs-vsctl list queue               # colas creadas en OVS
cpe1$ iperf3 -s -p 5005 &                   # servidor del flujo prioritario
cpe1$ iperf3 -s -p 5201 &                   # servidor del flujo normal
h1$ iperf3 -c 192.168.255.254 -u -b 8M -p 5005 -t 20 &   # flujo prioritario (≥ 3,4 Mbps)
h1$ iperf3 -c 192.168.255.254 -u -b 8M -p 5201 -t 20     # flujo normal (total ≤ 7,5 Mbps)
```

Sede 2: puerto 31881.

</details>

<details>
<summary><b>6. Grafana (opcional)</b></summary>

```bash
$ docker ps | grep grafana                  # contenedor de Grafana levantado
$ docker logs grafana 2>&1 | grep -i provision   # datasource y dashboard cargados sin errores
h1$ ping -s 1000 -i 0.2 10.100.3.3          # genera tráfico para ver subir las gráficas
```

En `http://localhost:3000` (admin/admin): *Dashboards → SD-WAN*, y *Data sources → Prometheus → Test*.

</details>

<details>
<summary><b>7. Ryu en la central para los bcg (opcional)</b></summary>

```bash
bcg1$ ovs-vsctl show                        # brint y brwan conectados a 10.255.0.3:6633
$ kubectl -n rdsv get pods | grep vnf-ryu   # pods Ryu de las dos sedes en Running
$ curl -s localhost:31990/stats/switches    # los dos bridges del bcg en Ryu ([1, 2])
$ curl -s localhost:31990/stats/flow/2      # flujos de brwan instalados por Ryu
$ curl -s localhost:31990/qos/queue/0000000000000001   # cola de 5 Mbps en vxlan2
bcg1$ ovs-vsctl list qos                    # QoS creada en el bcg
cpe1$ iperf3 -s                             # servidor para medir la subida
h1$ iperf3 -c 192.168.255.254 -t 10         # ~5 Mbps con el opcional activo
$ kubectl -n rdsv delete pod vnf-ryu-site1  # sin controlador la sede pierde salida (fail_mode secure)
bcg1$ ovs-ofctl dump-flows brint            # tras pararlo: solo actions=NORMAL
```

Sede 2: puerto 31991.

</details>

<details>
<summary><b>8. Balanceo de carga con P4 (opcional)</b></summary>

```bash
wan1$ simple_switch_CLI                     # CLI del switch BMv2
> table_dump wan_ctrl                       # reglas de 44000 con ecmp_select 1 y 2
h2$ iperf3 -s                               # servidor en h2
wan1$ tcpdump -nn -i net1 'tcp port 5201'   # parte de los flujos por MPLS
wan1$ tcpdump -nn -i cpewan 'tcp port 5201' # parte de los flujos por VXLAN
h1$ iperf3 -c 10.20.2.2 -P 8 -t 20          # 8 flujos TCP para ver el reparto
h1$ iperf3 -c 10.20.2.2 -u -b 2M -P 8 -t 10 # lo mismo con UDP
wan1$ ip -s link show net1                  # contador TX de MPLS
wan1$ ip -s link show cpewan                # contador TX de VXLAN
```

| Prueba desde h1 | Debe ir solo por |
|---|---|
| `ping 10.20.2.2` (ICMP) | `cpewan` |
| `iperf3 -c 10.20.2.200 -P 8` (VoIP) | `net1` |
| `ping 10.20.0.254` (voip-gw) | `net1` |

</details>
