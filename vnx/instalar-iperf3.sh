#!/bin/bash
# Instala iperf3 en el root filesystem de las maquinas VNX, como indica el
# enunciado (vnx --modify-rootfs). Solo se hace si todavia no esta instalado,
# porque el cambio queda guardado en el rootfs para los siguientes despliegues.

set -e

ROOTFS=/usr/share/vnx/filesystems/rootfs_lxc_ubuntu64

# El rootfs es de root y un usuario normal no puede entrar en él, así que se
# comprueba con sudo. Se mira con y sin la subcarpeta rootfs/ (rootfs LXC de VNX)
if sudo test -x "$ROOTFS/rootfs/usr/bin/iperf3" || sudo test -x "$ROOTFS/usr/bin/iperf3"; then
  echo "iperf3 ya esta instalado en el rootfs de VNX"
  exit 0
fi

echo "iperf3 no esta instalado. Se va a arrancar el rootfs en modo directo."
echo "Cuando aparezca el login, haz lo siguiente:"
echo "  1. Login: root / xxxx"
echo "  2. echo 'nameserver 8.8.8.8' > /etc/resolv.conf"
echo "  3. apt-get update && apt-get install -y iperf3"
echo "  4. halt -p"
echo

sudo vnx --modify-rootfs "$(readlink -f "$ROOTFS")"

echo "Rootfs modificado"
