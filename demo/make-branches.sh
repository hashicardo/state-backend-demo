#!/usr/bin/env bash
# (Re)creates demo branches from origin/main and pushes them. Safe to re-run.
#
#   ./demo/make-branches.sh migrate    before the demo  -> demo/migrate-to-hcp
#   ./demo/make-branches.sh policies   after the migration PR is merged
#                                      -> demo/new-storage, demo/wrong-region
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"

git diff --quiet && git diff --cached --quiet || { echo "Commit or stash your changes first."; exit 1; }
start=$(git rev-parse --abbrev-ref HEAD)
git fetch -q origin main

branch() { # name, demo dir, commit message
  git checkout -q -B "$1" origin/main
  cp -R "demo/$2/." .
  git add -A -- infra scripts .github
  git commit -q -m "$3"
  git push -q -f -u origin "$1"
  echo "pushed $1 -> open a PR: gh pr create --head $1 --fill"
}

case "${1:-}" in
  migrate)
    branch demo/migrate-to-hcp 01-migrate-to-hcp "Move Terraform state from Azure storage to HCP Terraform"
    ;;
  policies)
    git show origin/main:infra/backend.tf | grep -q 'cloud {' || { echo "Merge the migration PR first."; exit 1; }
    branch demo/new-storage 02-new-storage "Add storage account for application logs"
    branch demo/wrong-region 03-wrong-region "Add identity for DR region"
    ;;
  *)
    echo "usage: $0 migrate|policies"; exit 1
    ;;
esac

git checkout -q "$start"
