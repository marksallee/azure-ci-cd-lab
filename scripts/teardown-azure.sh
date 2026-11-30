#!/usr/bin/env bash
# Removes everything the lab created in Azure: the resource group (and all three
# apps, the environment and the log workspace in it) plus the Entra app.
#   usage: scripts/teardown-azure.sh
# Run it as the same owner-level account used for bootstrap-azure.sh. Afterwards,
# the local Terraform state in infra/ is obsolete and can be deleted.
set -euo pipefail

RG="rg-cicdlab"
APP_DISPLAY_NAME="azure-ci-cd-lab-github"

echo "Resource group to delete:"
az group show -n "$RG" --query "{name:name, location:location}" -o tsv || { echo "$RG not found"; }
echo "Entra app to delete: $APP_DISPLAY_NAME"

read -r -p "Delete both? (type yes) " ans
[ "$ans" = "yes" ] || { echo "aborted"; exit 1; }

az group delete -n "$RG" --yes --no-wait
APP_ID="$(az ad app list --display-name "$APP_DISPLAY_NAME" --query '[0].appId' -o tsv)"
if [ -n "$APP_ID" ]; then az ad app delete --id "$APP_ID"; fi
echo "Teardown started. Confirm with: az group list -o table"
echo "Role assignments of the deleted identity are cleaned up automatically."
