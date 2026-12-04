# One-time bootstrap, run locally (az login + GITHUB_TOKEN=$(gh auth token)):
#   - storage account that holds the pipeline's Terraform state
#   - Entra app trusted by GitHub Actions (OIDC) and, later, by HCP Terraform
#   - the private GitHub repo plus the Actions variables the pipeline reads

locals {
  tags = {
    owner       = "platform-team"
    cost_centre = "CC-1234"
    environment = "dev"
  }

  suffix = substr(sha1(data.azurerm_subscription.current.subscription_id), 0, 8)

  # GitHub's OIDC sub claim uses immutable IDs: repo:<owner>@<owner_id>/<repo>@<repo_id>
  repo = "${var.github_owner}@${data.github_organization.this.id}/${github_repository.this.name}@${github_repository.this.repo_id}"
}

data "azurerm_subscription" "current" {}
data "azuread_client_config" "current" {}

data "github_organization" "this" {
  name         = var.github_owner
  summary_only = true
}

# --- State backend -----------------------------------------------------------

resource "azurerm_resource_group" "tfstate" {
  name     = "rg-kpmg-tfstate"
  location = var.location
  tags     = local.tags
}

resource "azurerm_storage_account" "tfstate" {
  name                              = "sttfstate${local.suffix}"
  resource_group_name               = azurerm_resource_group.tfstate.name
  location                          = azurerm_resource_group.tfstate.location
  account_tier                      = "Standard"
  account_replication_type          = "LRS"
  min_tls_version                   = "TLS1_2"
  allow_nested_items_to_be_public   = false
  shared_access_key_enabled         = false
  default_to_oauth_authentication   = true
  infrastructure_encryption_enabled = true
  tags                              = local.tags

  blob_properties {
    versioning_enabled = true

    delete_retention_policy {
      days = 7
    }
  }
}

resource "azurerm_storage_container" "tfstate" {
  name                  = "tfstate"
  storage_account_id    = azurerm_storage_account.tfstate.id
  container_access_type = "private"
}

# --- Identity: GitHub Actions now, HCP Terraform after the migration ---------

resource "azuread_application" "pipeline" {
  display_name = "sp-${var.github_repository}"
  owners       = [data.azuread_client_config.current.object_id]
}

resource "azuread_service_principal" "pipeline" {
  client_id = azuread_application.pipeline.client_id
  owners    = [data.azuread_client_config.current.object_id]
}

resource "azuread_application_federated_identity_credential" "github" {
  for_each = {
    main         = "repo:${local.repo}:ref:refs/heads/main"
    pull-request = "repo:${local.repo}:pull_request"
  }

  application_id = azuread_application.pipeline.id
  display_name   = "github-${each.key}"
  audiences      = ["api://AzureADTokenExchange"]
  issuer         = "https://token.actions.githubusercontent.com"
  subject        = each.value
}

resource "azuread_application_federated_identity_credential" "hcp" {
  for_each = toset(["plan", "apply"])

  application_id = azuread_application.pipeline.id
  display_name   = "hcp-${var.tfc_workspace}-${each.key}"
  audiences      = ["api://AzureADTokenExchange"]
  issuer         = "https://app.terraform.io"
  subject        = "organization:${var.tfc_organization}:project:${var.tfc_project}:workspace:${var.tfc_workspace}:run_phase:${each.key}"
}

resource "azurerm_role_assignment" "contributor" {
  scope                = data.azurerm_subscription.current.id
  role_definition_name = "Contributor"
  principal_id         = azuread_service_principal.pipeline.object_id
}

resource "azurerm_role_assignment" "state_blob" {
  scope                = azurerm_storage_account.tfstate.id
  role_definition_name = "Storage Blob Data Contributor"
  principal_id         = azuread_service_principal.pipeline.object_id
}

# Whoever runs this bootstrap migrates the state from their laptop during the demo
resource "azurerm_role_assignment" "state_blob_operator" {
  scope                = azurerm_storage_account.tfstate.id
  role_definition_name = "Storage Blob Data Contributor"
  principal_id         = data.azuread_client_config.current.object_id
}

# --- GitHub repo + Actions variables -----------------------------------------

resource "github_repository" "this" {
  name                   = var.github_repository
  description            = "Terraform in GitHub Actions: azurerm backend to HCP Terraform"
  visibility             = "public"
  has_issues             = false
  has_wiki               = false
  has_projects           = false
  delete_branch_on_merge = true
}

locals {
  actions_variables = {
    ARM_CLIENT_ID       = azuread_application.pipeline.client_id
    ARM_TENANT_ID       = data.azurerm_subscription.current.tenant_id
    ARM_SUBSCRIPTION_ID = data.azurerm_subscription.current.subscription_id
    TFSTATE_RG          = azurerm_resource_group.tfstate.name
    TFSTATE_SA          = azurerm_storage_account.tfstate.name
    TFSTATE_CONTAINER   = azurerm_storage_container.tfstate.name
    TFSTATE_KEY         = "infra.tfstate"
  }
}

resource "github_actions_variable" "this" {
  for_each = local.actions_variables

  repository    = github_repository.this.name
  variable_name = each.key
  value         = each.value
}
