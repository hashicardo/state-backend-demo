terraform {
  required_version = ">= 1.17.0"

  required_providers {
    tfe = {
      source  = "hashicorp/tfe"
      version = "~> 0.84"
    }
    github = {
      source  = "integrations/github"
      version = "~> 6.13"
    }
  }
}

# Auth: terraform login
provider "tfe" {
  organization = var.tfc_organization
}

# Auth: export GITHUB_TOKEN=$(gh auth token)
provider "github" {
  owner = var.github_owner
}
