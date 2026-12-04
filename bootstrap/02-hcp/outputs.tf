output "workspace_url" {
  value = "https://app.terraform.io/app/${var.tfc_organization}/workspaces/${tfe_workspace.this.name}"
}

output "workspace_id" {
  value = tfe_workspace.this.id
}
