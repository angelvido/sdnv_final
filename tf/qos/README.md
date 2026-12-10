# QoS del grupo 8

En cada sede, el tráfico de subida desde la sede remota hacia el CPE sale de `brint` por `axscpe` en la KNF `access`. Ese puerto usa una disciplina `linux-htb` con un máximo total de **7,5 Mbit/s**. La cola 1 garantiza **3,4 Mbit/s** al tráfico destinado a `192.168.255.254:5005` y la cola 0 usa el resto. Ambas colas pueden aprovechar ancho de banda disponible hasta el máximo total. Se incluyen TCP y UDP porque el enunciado especifica el puerto de destino sin distinguir el protocolo de transporte.

Cada pod `access` y `cpe` ejecuta Ryu junto a Open vSwitch. Los dos puentes `brint` usan OpenFlow 1.3. La tabla 0 clasifica el tráfico y la tabla 1 reenvía entre los dos extremos. En el CPE el puerto OpenFlow `LOCAL` conecta el túnel con la interfaz Linux `brint`, donde se mantienen la IP `192.168.255.254` y el NAT. OpenFlow, REST y OVSDB usan direcciones locales al pod.

Terraform instala la configuración con el arranque de los pods. El contenedor principal aplica las reglas mediante `rest_conf_switch`, `rest_qos` y `ofctl_rest` de Ryu. Los recursos de QoS se aplican al desplegar el escenario de la forma habitual en la VM.

## Verificar en la VM

Desde la VM, con los pods desplegados y el escenario de sedes conectado, sustituye `site1` por la sede que estés comprobando:

```bash
kubectl -n rdsv exec vnf-access-site1 -c vnf-access -- ovs-ofctl -O OpenFlow13 dump-flows brint
kubectl -n rdsv exec vnf-access-site1 -c vnf-access -- ovs-vsctl list QoS
kubectl -n rdsv exec vnf-access-site1 -c vnf-access -- curl -fsS http://127.0.0.1:8080/qos/rules/0000000000000001
kubectl -n rdsv exec vnf-cpe-site1 -c vnf-cpe -- ovs-ofctl -O OpenFlow13 dump-flows brint
```

En access, comprueba las dos reglas hacia el puerto de destino 5005 con acción `set_queue:1` y el reenvío en ambos sentidos en la tabla 1. En CPE, comprueba que la tabla 1 conecta el puerto 1 con `LOCAL`.

Para generar carga, arranca dos servidores `iperf` (versión 2) en el contenedor CPE, en terminales distintas:

```bash
kubectl -n rdsv exec vnf-cpe-site1 -c vnf-cpe -- iperf -s -u -B 192.168.255.254 -p 5005 -i 1
kubectl -n rdsv exec vnf-cpe-site1 -c vnf-cpe -- iperf -s -u -B 192.168.255.254 -p 5006 -i 1
```

Desde un host remoto de esa sede, lanza tráfico hacia ambos servidores a la vez:

```bash
iperf -c 192.168.255.254 -u -p 5005 -b 8M -t 25 &
iperf -c 192.168.255.254 -u -p 5006 -b 8M -t 25 &
wait
```

Compara las tasas en los servidores durante el intervalo común y consulta los contadores de las colas:

```bash
kubectl -n rdsv exec vnf-access-site1 -c vnf-access -- ovs-ofctl -O OpenFlow13 queue-stats brint 2
kubectl -n rdsv exec vnf-access-site1 -c vnf-access -- tc -s class show dev axscpe
```

En congestión, la clase de 5005 debe obtener aproximadamente 3,4 Mbit/s o más según los contadores de la clase. El total debe quedar en torno al límite de 7,5 Mbit/s. El caudal de aplicación que informa `iperf` es menor por la sobrecarga de cabeceras. Repite en la otra sede.
