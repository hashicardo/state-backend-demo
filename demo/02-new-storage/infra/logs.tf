# New request: a storage account for application logs.
resource "azurerm_storage_account" "logs" {
  name                     = "stlogs${local.suffix}"
  resource_group_name      = azurerm_resource_group.this.name
  location                 = azurerm_resource_group.this.location
  account_tier             = "Standard"
  account_replication_type = "LRS"
  min_tls_version          = "TLS1_2"

  # DEMO STEP 1 (P2 mandatory tags): uncomment and push.
  # tags = local.tags

  # DEMO STEP 2 (P3 encryption at rest, overridable): uncomment and push for a clean pass.
  # infrastructure_encryption_enabled = true
}
