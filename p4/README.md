# Reenvío P4 de la KNF WAN

[`wan.p4`](wan.p4) implementa en BMv2 la política de reenvío de la [P3.2](../doc/rdsv-p32.md#5-configuración-y-aplicación-de-políticas-de-la-sd-wan). Extrae las cabeceras Ethernet e IPv4 y usa una tabla con las prioridades de las [reglas de OpenFlow](../json/). Las tramas válidas se reenvían con sus cabeceras originales.

| Entrada | Coincidencia | Salida |
| --- | --- | --- |
| Access (1, `axswan`) | Prefijo IPv4 de telefonía de la sede remota | MPLS (2, `net1`) |
| Access (1) | MAC de `voip-gw`, `00:00:00:00:00:20` | MPLS (2) |
| Access (1) | Broadcast Ethernet | MPLS (2) y CPE (3) |
| Access (1) | Resto | CPE (3, `cpewan`) |
| MPLS (2) o CPE (3) | Cualquier trama válida | Access (1) |

El CPE conecta con el túnel VXLAN entre sedes. El controlador traduce las reglas comunes y selecciona el prefijo remoto según la sede del switch. Para `site1` instala `10.20.2.192/26` y para `site2`, `10.20.1.192/26`.

## Compilar

Desde la raíz del repositorio, con `p4c-bm2-ss` instalado:

```bash
salida=$(mktemp -d)
p4c-bm2-ss --std p4-16 \
    --p4runtime-files "$salida/wan.p4info.txt" \
    -o "$salida/wan.json" p4/wan.p4
```

## Cargar el programa y sus reglas

Con BMv2 arrancado y su dirección P4Runtime accesible desde el controlador:

```bash
python3 -m venv "$salida/venv"
"$salida/venv/bin/python" -m pip install -r p4/requirements.txt
"$salida/venv/bin/python" p4/controller.py \
    --site site1 --address 127.0.0.1:9559 \
    --p4info "$salida/wan.p4info.txt" --pipeline "$salida/wan.json"
```

Ejecuta una vez por switch con el nombre de la sede y su dirección. Usa `--device-id` si BMv2 se arrancó con un identificador distinto de `0`. Cada ejecución carga de nuevo el pipeline, el grupo multicast y las seis reglas de la sede.
