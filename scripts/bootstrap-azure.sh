#!/usr/bin/env bash
# One-time Azure setup, run by you with an OWNER-level account after `az login`.
#   usage: scripts/bootstrap-azure.sh <github-owner/repo> [location]
#
# Creates:
#   - the resource group the lab lives in (the only thing the pipeline can touch)
#   - an Entra app registration + service principal for GitHub Actions
#   - three federated credentials (dev, staging, prod): GitHub proves who it is
#     with a short-lived token, so there is NO stored password or secret
#   - Contributor for that identity on that ONE resource group (least privilege)
# Also registers the resource providers Container Apps needs.
#
# Order: this script -> terraform apply (infra/) -> scripts/configure-github.sh
set -euo pipefail

REPO="${1:?usage: $0 <github-owner/repo> [location]}"
LOCATION="${2:-westus2}"
APP_NAME="cicdlab" # must match var.app_name in infra/variables.tf
APP_DISPLAY_NAME="azure-ci-cd-lab-github"
RG="rg-${APP_NAME}"

SUB_ID="$(az account show --query id -o tsv)"
TENANT_ID="$(az account show --query tenantId -o tsv)"
echo ">> Subscription: $SUB_ID  Tenant: $TENANT_ID  Repo: $REPO  Region: $LOCATION"

echo ">> Registering resource providers (once, needs owner rights)"
for p in Microsoft.App Microsoft.OperationalInsights; do
  az provider register --namespace "$p" --wait
done

echo ">> Resource group $RG"
az group create -n "$RG" -l "$LOCATION" -o none

echo ">> Entra app registration + service principal"
APP_ID="$(az ad app list --display-name "$APP_DISPLAY_NAME" --query '[0].appId' -o tsv)"
if [ -z "$APP_ID" ]; then
  APP_ID="$(az ad app create --display-name "$APP_DISPLAY_NAME" --query appId -o tsv)"
fi
az ad sp show --id "$APP_ID" >/dev/null 2>&1 || az ad sp create --id "$APP_ID" -o none

# Newer GitHub repos put numeric IDs in the OIDC subject:
#   repo:<owner>@<owner_id>/<repo>@<repo_id>:environment:<env>
# Azure only accepts an EXACT match (error AADSTS700213 otherwise). Look the IDs up
# with gh when possible; set OIDC_SUBJECT_PREFIX yourself to override, for example
# OIDC_SUBJECT_PREFIX="repo:owner/repo" for a repo that still uses the classic form.
if [ -z "${OIDC_SUBJECT_PREFIX:-}" ]; then
  if command -v gh >/dev/null 2>&1 && \
     ids="$(gh api "repos/${REPO}" --jq '[.owner.login, (.owner.id|tostring), .name, (.id|tostring)] | join(" ")' 2>/dev/null)"; then
    read -r gh_owner gh_owner_id gh_repo gh_repo_id <<<"$ids"
    OIDC_SUBJECT_PREFIX="repo:${gh_owner}@${gh_owner_id}/${gh_repo}@${gh_repo_id}"
  else
    OIDC_SUBJECT_PREFIX="repo:${REPO}"
  fi
fi
echo ">> Federated credentials (one per GitHub environment), subject prefix: ${OIDC_SUBJECT_PREFIX}"
for env in dev staging prod; do
  name="github-${env}"
  params="{
    \"name\": \"$name\",
    \"issuer\": \"https://token.actions.githubusercontent.com\",
    \"subject\": \"${OIDC_SUBJECT_PREFIX}:environment:${env}\",
    \"audiences\": [\"api://AzureADTokenExchange\"]
  }"
  if az ad app federated-credential list --id "$APP_ID" --query "[?name=='$name'].name" -o tsv | grep -q .; then
    az ad app federated-credential update --id "$APP_ID" --federated-credential-id "$name" --parameters "$params" -o none
    echo "   updated $name -> ${OIDC_SUBJECT_PREFIX}:environment:${env}"
  else
    az ad app federated-credential create --id "$APP_ID" --parameters "$params" -o none
    echo "   created $name -> ${OIDC_SUBJECT_PREFIX}:environment:${env}"
  fi
done

echo ">> Role assignment: Contributor on $RG only"
SP_OBJ_ID="$(az ad sp show --id "$APP_ID" --query id -o tsv)"
az role assignment create --assignee-object-id "$SP_OBJ_ID" --assignee-principal-type ServicePrincipal \
  --role Contributor --scope "/subscriptions/$SUB_ID/resourceGroups/$RG" -o none || true

cat <<EOF

=== Done. Next ===
1. Create the platform:  cd infra && cp terraform.tfvars.example terraform.tfvars
                         export ARM_SUBSCRIPTION_ID=$SUB_ID
                         terraform init && terraform plan   (review, then apply)
2. Then export these and run scripts/configure-github.sh:
export AZURE_CLIENT_ID=$APP_ID
export AZURE_TENANT_ID=$TENANT_ID
export AZURE_SUBSCRIPTION_ID=$SUB_ID

Reminder: confirm your Azure budget alert is set, and tear the lab down when finished.
EOF
