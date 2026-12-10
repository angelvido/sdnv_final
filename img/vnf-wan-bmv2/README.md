# Imagen BMv2 de la KNF WAN

Esta imagen ejecuta `simple_switch_grpc` y ofrece P4Runtime en el puerto TCP `9559`. Arranca con `--no-p4`. El controlador carga el programa y sus reglas según la sede antes de que BMv2 pueda reenviar tráfico.

## Construir

Desde la raíz del repositorio:

```bash
docker build --platform linux/amd64 -t vnf-wan-bmv2:dev img/vnf-wan-bmv2
docker run --rm --platform linux/amd64 --entrypoint simple_switch_grpc vnf-wan-bmv2:dev --version
```

La imagen base está fijada por digest. Usa un host Docker compatible con `linux/amd64`, como la VM del laboratorio si `uname -m` devuelve `x86_64`.

## Ejecutar una prueba local

Para arrancar el servicio P4Runtime sin los tres enlaces de la WAN, sustituye los argumentos predeterminados del Dockerfile:

```bash
docker run --rm -d --platform linux/amd64 --name wan-bmv2-prueba \
  -p 127.0.0.1:9559:9559 vnf-wan-bmv2:dev \
  --no-p4 -- --grpc-server-addr 0.0.0.0:9559

docker logs wan-bmv2-prueba
docker exec wan-bmv2-prueba ss -ltn 'sport = :9559'
```

Debe aparecer un socket en escucha en el puerto `9559`. Puedes usar ese contenedor para cargar el programa y las reglas por P4Runtime siguiendo la [guía del controlador P4](../../p4/README.md). La comprobación de reenvío requiere interfaces de datos. Para detener la prueba:

```bash
docker stop wan-bmv2-prueba
```

En el despliegue integrado, los argumentos predeterminados del Dockerfile asocian `axswan` (VXLAN hacia access), `net1` (MPLS) y `cpewan` (VXLAN hacia CPE) a los puertos BMv2 1, 2 y 3. El despliegue debe preparar y levantar esas interfaces en el pod antes de iniciar el switch.

## Publicar en Docker Hub

Sustituye `tu_usuario` por la cuenta de Docker Hub del grupo. Crea en esa cuenta un repositorio público llamado `vnf-wan-bmv2` y ejecuta:

```bash
DOCKERHUB_USUARIO=tu_usuario
IMAGEN="$DOCKERHUB_USUARIO/vnf-wan-bmv2:0.1.0"

docker login --username "$DOCKERHUB_USUARIO"
docker tag vnf-wan-bmv2:dev "$IMAGEN"
docker push "$IMAGEN"
```

Desde la VM, comprueba que la etiqueta publicada se puede descargar:

```bash
docker pull --platform linux/amd64 "$IMAGEN"
docker run --rm --platform linux/amd64 --entrypoint simple_switch_grpc "$IMAGEN" --version
```

Si usas otra terminal para la comprobación, vuelve a definir `IMAGEN`. La prueba con Docker confirma la descarga en la VM. La descarga desde Kubernetes se verifica cuando el pod WAN usa esa misma etiqueta.

## Relación con `vnf-ctrl`

La [sección 2.2 del enunciado](../../doc/rdsv-final.md#22-repositorio-público-de-imágenes-docker) pide una imagen para la KNF de control en `img/vnf-ctrl`, con un `README.txt` de integrantes incluido mediante `COPY`. La diapositiva 9 pide publicar la imagen BMv2 de la **KNF WAN** en un repositorio propio. La diapositiva 6 dibuja BMv2 dentro de WAN y el controlador P4 como componente separado.

Este Dockerfile corresponde a WAN. Si se empaqueta el controlador P4 para cubrir la entrega de `vnf-ctrl`, su Dockerfile va en `img/vnf-ctrl/` y ejecuta el controlador descrito en la [guía P4](../../p4/README.md).
