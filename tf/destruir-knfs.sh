#!/bin/bash
# Destruye las KNFs (access, cpe, wan) desplegadas con Terraform

cd "$(dirname "$0")"

terraform destroy -var-file=dev2.tfvars -auto-approve
