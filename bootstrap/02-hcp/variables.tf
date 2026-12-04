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

variable "terraform_version" {
  type    = string
  default = "1.17.3"
}

variable "github_owner" {
  type    = string
  default = "hashicardo"
}

variable "github_repository" {
  type    = string
  default = "state-backend-demo"
}

# Branch protection on a private repo needs GitHub Team (or higher) on the org.
variable "enable_branch_protection" {
  type    = bool
  default = true
}
