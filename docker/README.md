# Telemetría gNMI de isp1 e isp2

El stack adapta el módulo 3 de la práctica P1.4 al escenario del [reto final](../doc/rdsv-final.md#3-configuración-de-stack-de-telemetría). gNMIc muestrea las estadísticas de interfaces cada 5 segundos para Prometheus y el tema Kafka `traffic-stats`. Los cambios de estado administrativo y operativo se publican en `interface-status`.

## Arranque en la VM

Con el escenario Containerlab levantado, comprueba que `isp1` e `isp2` están conectados a la red Docker `clab`. Ejecuta desde esta carpeta en la VM. Si el repositorio está en `~/shared`, usa una copia de la carpeta `docker` fuera del directorio compartido para que Prometheus pueda leer su configuración.

```bash
docker network inspect clab
docker compose config --quiet
docker compose up -d
docker compose ps
docker compose logs -f gnmic
```

Usa `sudo` si la VM lo requiere para acceder a Docker.

## Comprobar Prometheus

1. Abre `http://localhost:9090/targets` desde la VM y comprueba que el *scrape* de gNMIc figura como `UP`.
2. Genera tráfico que atraviese las interfaces de los dos routers. En `http://localhost:9090/graph`, usa el autocompletado para localizar las métricas de bytes o paquetes de entrada y salida.
3. Aplica `rate(nombre_de_la_metrica[1m])` tras acumular muestras y comprueba que aparecen series identificables por router e interfaz. Guarda una gráfica del tráfico generado.

## Comprobar Kafka

En terminales separadas, ejecuta estos consumidores. Sin `--from-beginning` muestran las notificaciones que llegan durante la prueba.

```bash
docker compose exec kafka kafka-console-consumer.sh --bootstrap-server kafka:9092 --topic traffic-stats
docker compose exec kafka kafka-console-consumer.sh --bootstrap-server kafka:9092 --topic interface-status
```

Comprueba que `traffic-stats` recibe muestras de los dos routers cada 5 segundos. Con el consumidor de `interface-status` activo, cambia el estado de una interfaz de datos de prueba y restáuralo. Repite en el otro router. Comprueba que aparecen el router, la interfaz y el estado en los eventos. Conserva una muestra de cada tema para la memoria.

Para detener el stack de telemetría, ejecuta `docker compose down` desde esta carpeta.
