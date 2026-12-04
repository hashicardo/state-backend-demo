variable "subscription_id" {
  type = string
}

variable "location" {
  type    = string
  default = "uksouth"
}

variable "github_owner" {
  type    = string
  default = "hashicardo"
}

variable "github_repository" {
  type    = string
  default = "state-backend-demo"
}

# Used for the HCP Terraform federated credentials (stage 02 creates the workspace)
variable "tfc_organization" {
  type    = string
  default = "r2-org"
}

variable "tfc_project" {
  type    = string
  default = "KPMG"
}

variable "tfc_workspace" {
  type    = string
  default = "state-backend-demo"
}
