# One-time bootstrap, run before the demo (terraform login + GITHUB_TOKEN=$(gh auth token)):
#   - empty CLI-driven workspace in the KPMG project (inherits the project's policy set)
#   - Azure dynamic credentials, reusing the Entra app from stage 01
#   - team token scoped to this workspace, stored as the GitHub secret TF_API_TOKEN

data "terraform_remote_state" "azure" {
  backend = "local"

  config = {
    path = "../01-azure-github/terraform.tfstate"
  }
}

locals {
  azure = data.terraform_remote_state.azure.outputs
}

data "tfe_project" "this" {
  name = var.tfc_project
}

resource "tfe_workspace" "this" {
  name              = var.tfc_workspace
  project_id        = data.tfe_project.this.id
  description       = "Driven from GitHub Actions (${var.github_owner}/${var.github_repository}). State migrated from Azure storage."
  terraform_version = var.terraform_version
  tag_names         = ["azure", "github-actions", "demo"]
  queue_all_runs    = false
}

resource "tfe_workspace_settings" "this" {
  workspace_id   = tfe_workspace.this.id
  execution_mode = "remote"
}

locals {
  workspace_env = {
    TFC_AZURE_PROVIDER_AUTH = "true"
    TFC_AZURE_RUN_CLIENT_ID = local.azure.client_id
    ARM_SUBSCRIPTION_ID     = local.azure.subscription_id
    ARM_TENANT_ID           = local.azure.tenant_id
  }
}

resource "tfe_variable" "env" {
  for_each = local.workspace_env

  workspace_id = tfe_workspace.this.id
  category     = "env"
  key          = each.key
  value        = each.value
}

# --- Least-privilege token for the pipeline ----------------------------------

resource "tfe_team" "pipeline" {
  name       = "gh-actions-${var.tfc_workspace}"
  visibility = "organization"
}

resource "tfe_team_access" "pipeline" {
  team_id      = tfe_team.pipeline.id
  workspace_id = tfe_workspace.this.id
  access       = "write"
}

resource "tfe_team_token" "pipeline" {
  team_id     = tfe_team.pipeline.id
  description = "GitHub Actions ${var.github_owner}/${var.github_repository}"
}

resource "github_actions_secret" "tf_api_token" {
  repository      = var.github_repository
  secret_name     = "TF_API_TOKEN"
  plaintext_value = tfe_team_token.pipeline.token
}

# --- Merge gate: a failed plan (incl. policy failures) blocks the PR ---------

data "github_repository" "this" {
  name = var.github_repository
}

resource "github_branch_protection" "main" {
  count = var.enable_branch_protection ? 1 : 0

  repository_id = data.github_repository.this.node_id
  pattern       = "main"

  required_status_checks {
    strict   = false
    contexts = ["plan"]
  }
}
