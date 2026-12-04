# GitHub Actions + Terraform: Azure storage backend → HCP Terraform

**Story:** KPMG already runs Terraform from GitHub Actions, with state in an Azure storage
account. We move the state to HCP Terraform **with a pull request**, show the pipeline still
runs the same `terraform plan` / `terraform apply`, and then show what HCP Terraform adds:
the KPMG project's Terraform policy guardrails blocking non-compliant changes in the PR.

Everything deployed is roughly **$0 at rest**: RG, VNet + subnets, NSG, user-assigned identity,
storage accounts.

| Path | Purpose | State |
|---|---|---|
| `infra/` | The workload the pipeline deploys | Azure storage → HCP Terraform |
| `.github/workflows/terraform.yml` | `plan` on PR (+ PR comment), `apply` on merge to `main` | |
| `bootstrap/01-azure-github/` | State storage account, Entra app (OIDC for GitHub *and* HCP), this private repo + Actions variables | local |
| `bootstrap/02-hcp/` | Empty workspace `r2-org/KPMG/state-backend-demo`, Azure dynamic credentials, team token → `TF_API_TOKEN` secret, branch protection | local |
| `demo/` | Files for the demo branches + `make-branches.sh` | |

Guardrails (policy set from [hashicardo/tfpolicy-demo](https://github.com/hashicardo/tfpolicy-demo), attached to the **KPMG** project, so the new workspace inherits it):

| # | Rule | Enforcement |
|---|---|---|
| P1 | Regions `uksouth`, `ukwest` only | mandatory |
| P2 | Tags `owner`, `cost_centre`, `environment` (dev/test/prod) | mandatory |
| P3 | Storage accounts: `infrastructure_encryption_enabled = true` | mandatory_overridable |

`infra/` passes all three from day one. That matters: policies evaluate the whole plan on
every run, and infrastructure encryption can't be added to an existing storage account
without replacing it.

## 0. Setup (before the demo, ~15 min)
```sh
az login && terraform login
export GITHUB_TOKEN=$(gh auth token)

# Azure state backend + identity + GitHub repo
cd bootstrap/01-azure-github
cp terraform.tfvars.example terraform.tfvars      # set subscription_id
terraform init && terraform apply

# Push the repo: the push to main runs the v1 pipeline, which deploys infra/ (state → Azure blob)
cd ../..
git init -b main && git add -A && git commit -m "Terraform pipeline with Azure storage backend"
git remote add origin https://github.com/hashicardo/state-backend-demo.git
git push -u origin main
gh run watch                                       # wait for the apply job

# HCP workspace (empty), dynamic creds, TF_API_TOKEN secret, branch protection
cd bootstrap/02-hcp
terraform init && terraform apply                  # private repo without GitHub Team: -var enable_branch_protection=false
cd ../..

./demo/make-branches.sh migrate                    # pushes demo/migrate-to-hcp (no PR yet)
```

## 1. Today: GitHub Actions → Azure, state in a storage account
Show:
- `.github/workflows/terraform.yml`: OIDC to Azure (no secrets), `init` with `-backend-config`,
  `fmt`, `validate`, `plan` on PRs (posted as a PR comment), `apply` on merge.
- `infra/backend.tf`: `backend "azurerm"` with Entra auth.
- The latest Actions run, and the state blob `tfstate/infra.tfstate` in the portal (`rg-kpmg-tfstate`).

Talk track: *"This works, but the state file is just a blob. No run history tied to it, no
policy gate, and the pipeline holds Azure permissions."*

## 2. Move the state to HCP Terraform with a PR
```sh
gh pr create --head demo/migrate-to-hcp --fill
```
Walk through the diff (three files):
1. `infra/backend.tf`: `backend "azurerm"` → `cloud { organization = "r2-org" … }`
2. Workflow: `setup-terraform` gets `cli_config_credentials_token`, and a one-time
   **Migrate state** step runs before `init`. `init` loses its `-backend-config` flags.
   **`plan` and `apply` steps are unchanged.**
3. `scripts/migrate-state.sh`: if the workspace has no state yet, init against the old
   azurerm backend (via `backend_override.tf`), then `terraform init -migrate-state -force-copy`.

In the PR check:
- *Migrate state* step: "Resources in Azure-backed state: N", then the copy to HCP Terraform.
- *terraform plan*: runs **remotely in HCP Terraform**, logs stream into the GitHub job,
  link to the run → **"No changes. Your infrastructure matches the configuration."**
- In HCP: workspace **States** tab (state version from the migration), the run, and the
  **policy evaluation: passed** (P1–P3, inherited from the KPMG project).

Merge the PR → `apply` job: migration skipped (state exists), `terraform apply` → no changes.

Talk track: the old blob stays untouched as a rollback copy; decommission it later.
Remote runs use **dynamic credentials** from the workspace, so after the migration the
GitHub pipeline no longer needs Azure access at all (the `ARM_*` variables only serve the
migration step and can be removed in a cleanup PR).

## 3. Same commands
Point at the workflow: still `terraform init`, `terraform plan`, `terraform apply`.
Engineers' local workflow is the same too: `terraform login`, then `terraform plan` from
`infra/` streams a remote run.

## 4. What HCP Terraform adds
```sh
./demo/make-branches.sh policies                   # needs the migration PR merged
gh pr create --head demo/new-storage --fill
gh pr create --head demo/wrong-region --fill
```

**`demo/new-storage`** adds a logs storage account with no tags and no infrastructure encryption.
1. PR check fails: **P2** (mandatory) lists the missing tags; **P3** shows as overridable.
   The PR comment and the HCP run show the policy messages. The merge is blocked.
2. Uncomment `tags = local.tags` in `infra/logs.tf` (GitHub web editor is fine) → only **P3** fails.
   Explain overrides: only users with *Manage policy overrides* can approve, on a real (non
   speculative) run, and every override is recorded.
3. Uncomment `infrastructure_encryption_enabled = true` → green → merge → `apply` creates it.

**`demo/wrong-region`** adds an identity in `westus` → **P1** blocks it. Change to `ukwest` → green.

Also show in the UI: run history linked to commits, state versions + diff (and rollback),
state locking, the policy set inherited from the project, the team-scoped token
(`gh-actions-state-backend-demo` team: write on this workspace only), workspace variables
with dynamic credentials (no secrets in GitHub besides the HCP token).

## Reset (run the demo again)
Simplest reliable reset is teardown + setup. If only step 2 was shown (nothing new applied in HCP):
```sh
git checkout main && git pull
git revert -m 1 HEAD --no-edit && git push        # back to the azurerm backend (blob state still matches); squash merge: drop -m 1
terraform -chdir=bootstrap/02-hcp apply -replace=tfe_workspace.this   # fresh, empty workspace
./demo/make-branches.sh migrate
```

## Teardown
```sh
# 1. Destroy the workload where its state lives now
cd infra
terraform init                     # after migration: cloud block → HCP workspace
terraform destroy                  # runs remotely with dynamic creds
cd ..
# (before migration: destroy via the pipeline/azurerm backend instead)

# 2. Bootstrap, in reverse
gh auth refresh -s delete_repo && export GITHUB_TOKEN=$(gh auth token)   # deleting the repo needs this scope
terraform -chdir=bootstrap/02-hcp destroy
terraform -chdir=bootstrap/01-azure-github destroy  # deletes the repo and the state storage account
az group delete -n NetworkWatcherRG --yes           # if Azure auto-created it
```
