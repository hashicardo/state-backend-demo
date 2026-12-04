# State lives in HCP Terraform. Plans and applies run remotely in the workspace,
# where the KPMG project's policy set is evaluated on every run.
terraform {
  cloud {
    organization = "r2-org"

    workspaces {
      name = "state-backend-demo"
    }
  }
}
