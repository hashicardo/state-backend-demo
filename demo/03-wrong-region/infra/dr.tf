# New request: an identity for a DR copy of the app, in the US.
resource "azurerm_user_assigned_identity" "dr" {
  name                = "id-${var.name_prefix}-dr"
  resource_group_name = azurerm_resource_group.this.name
  location            = "westus" # P1: only uksouth / ukwest are allowed - use "ukwest"
  tags                = local.tags
}
