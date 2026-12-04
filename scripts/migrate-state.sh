#!/usr/bin/env bash
# One-time state migration: azurerm backend -> HCP Terraform workspace.
#
# Skips if the workspace already has state. Otherwise it initialises against the
# old azurerm backend (via an override file, which takes precedence over the
# cloud block), then re-initialises with the cloud block and -migrate-state so
# Terraform copies the state across.
#
# Needs: TF_API_TOKEN, TF_CLOUD_ORGANIZATION, TF_CLOUD_WORKSPACE, TFSTATE_* and
# Azure OIDC env (ARM_*) for reading the old state. Run from the infra/ directory.
set -euo pipefail

api="https://app.terraform.io/api/v2"
ws_json=$(curl -sSf -H "Authorization: Bearer ${TF_API_TOKEN}" \
  "${api}/organizations/${TF_CLOUD_ORGANIZATION}/workspaces/${TF_CLOUD_WORKSPACE}")

if [[ $(jq -r '.data.relationships["current-state-version"].data // empty' <<<"$ws_json") != "" ]]; then
  echo "Workspace ${TF_CLOUD_ORGANIZATION}/${TF_CLOUD_WORKSPACE} already has state - nothing to migrate."
  exit 0
fi

echo "::group::Init against the old azurerm backend"
cat > backend_override.tf <<'HCL'
terraform {
  backend "azurerm" {
    use_oidc         = true
    use_azuread_auth = true
  }
}
HCL
terraform init -input=false \
  -backend-config="resource_group_name=${TFSTATE_RG}" \
  -backend-config="storage_account_name=${TFSTATE_SA}" \
  -backend-config="container_name=${TFSTATE_CONTAINER}" \
  -backend-config="key=${TFSTATE_KEY}"
echo "Resources in Azure-backed state: $(terraform state list | wc -l)"
echo "::endgroup::"

echo "::group::Migrate state to HCP Terraform"
rm backend_override.tf
terraform init -input=false -migrate-state -force-copy
echo "::endgroup::"
