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
