output "client_id" {
  value = azuread_application.pipeline.client_id
}

output "tenant_id" {
  value = data.azurerm_subscription.current.tenant_id
}

output "subscription_id" {
  value = data.azurerm_subscription.current.subscription_id
}

output "tfstate_storage_account" {
  value = azurerm_storage_account.tfstate.name
}

output "repo_clone_url" {
  value = github_repository.this.http_clone_url
}

# terraform init $(terraform -chdir=../bootstrap/01-azure-github output -raw backend_config_args)
output "backend_config_args" {
  value = join(" ", [
    "-backend-config=resource_group_name=${azurerm_resource_group.tfstate.name}",
    "-backend-config=storage_account_name=${azurerm_storage_account.tfstate.name}",
    "-backend-config=container_name=${azurerm_storage_container.tfstate.name}",
    "-backend-config=key=${local.actions_variables.TFSTATE_KEY}",
  ])
}
