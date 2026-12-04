# State lives in an Azure storage account (see bootstrap/01-azure-github).
# Partial config: the pipeline passes resource_group_name, storage_account_name,
# container_name and key with -backend-config.
terraform {
  backend "azurerm" {
    use_oidc         = true
    use_azuread_auth = true
  }
}
