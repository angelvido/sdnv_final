#!/bin/bash
# Despliega las KNFs (access, cpe, wan) con Terraform. Al terminar,
# post-deployment.tf lanza p4-rules.sh (reglas P4) y ryu-qos.sh (QoS).

set -e

cd "$(dirname "$0")"

# Versiones de los .tf que se usan en este trabajo
cp vnf-wan.tf.p4_bmv2           vnf-wan.tf            # vnf-wan con switch BMv2 (P4)
cp post-deployment.tf.p4_bmv2   post-deployment.tf    # reglas P4 + QoS tras el despliegue
cp vnf-access.tf.qos_sw         vnf-access.tf         # vnf-access con Ryu (QoS)

# Los pods Ryu de los bcg son opcionales: solo los crea vnx/deploy-ryu-bcg
rm -f vnf-ryu.tf

# prepare-k8slab borra los Pods y Services del namespace rdsv, así que un
# estado de Terraform anterior ya no se corresponde con la realidad.
# (prepare-k8slab intenta borrarlo, pero usa una ruta fija que no es la de este repo)
rm -rf .terraform .terraform.lock.hcl .terraform.tfstate.lock.info \
       terraform.tfstate terraform.tfstate.backup

terraform init
terraform apply -var-file=dev2.tfvars -auto-approve
