#!/usr/bin/env bash
# Configures the GitHub side: environments, the prod approval gate, and
# branch protection for main. Run it yourself: it changes repo settings but
# pushes no code.
#   usage: scripts/configure-github.sh <owner/repo>
#
# Without AZURE_* variables exported, the pipeline stays in DRY-RUN mode
# (ENABLE_AZURE=false): the whole flow, including the approval gate, runs but
# nothing is deployed. After scripts/bootstrap-azure.sh and `terraform apply`,
# export AZURE_CLIENT_ID, AZURE_TENANT_ID and AZURE_SUBSCRIPTION_ID and run this
# script again to switch to real deployments.
#
# Needs: `gh auth login` with admin rights on the repo.
# NOTE: required reviewers on PRIVATE repos need GitHub Pro/Team/Enterprise; on a
# free account the repo must be public for the approval gate to work.
set -euo pipefail

REPO="${1:?usage: $0 <owner/repo>}"
REVIEWER_LOGIN="$(gh api user --jq .login)"
REVIEWER_ID="$(gh api user --jq .id)"
echo ">> Repo: $REPO   Prod reviewer: $REVIEWER_LOGIN"

echo ">> Repo variables"
if [ -n "${AZURE_CLIENT_ID:-}" ] && [ -n "${AZURE_TENANT_ID:-}" ] && [ -n "${AZURE_SUBSCRIPTION_ID:-}" ]; then
  gh variable set AZURE_CLIENT_ID       --repo "$REPO" --body "$AZURE_CLIENT_ID"
  gh variable set AZURE_TENANT_ID       --repo "$REPO" --body "$AZURE_TENANT_ID"
  gh variable set AZURE_SUBSCRIPTION_ID --repo "$REPO" --body "$AZURE_SUBSCRIPTION_ID"
  gh variable set ENABLE_AZURE          --repo "$REPO" --body "true"
  echo "   ENABLE_AZURE=true (real deployments)"
else
  gh variable set ENABLE_AZURE          --repo "$REPO" --body "false"
  echo "   ENABLE_AZURE=false (dry run: no Azure variables were exported)"
fi

BRANCH_POLICY='"deployment_branch_policy":{"protected_branches":false,"custom_branch_policies":true}'

create_env() { # name, json-body
  echo ">> Environment: $1"
  echo "$2" | gh api --method PUT "repos/$REPO/environments/$1" --input - >/dev/null
  # only the main branch may deploy to this environment
  gh api --method POST "repos/$REPO/environments/$1/deployment-branches" -f name=main >/dev/null 2>&1 || true
}

create_env dev     "{$BRANCH_POLICY}"
create_env staging "{$BRANCH_POLICY}"
# prod: the manual approval gate. prevent_self_review is false only because this
# is a one-person lab; with a team it would be true.
create_env prod    "{\"prevent_self_review\":false,\"reviewers\":[{\"type\":\"User\",\"id\":$REVIEWER_ID}],$BRANCH_POLICY}"

echo ">> Branch protection on main (pull request + passing checks required)"
gh api --method PUT "repos/$REPO/branches/main/protection" --input - >/dev/null <<'JSON'
{
  "required_status_checks": { "strict": false, "contexts": ["test", "terraform-validate", "docker-build", "secret-scan", "dependency-scan", "iac-scan"] },
  "enforce_admins": false,
  "required_pull_request_reviews": { "required_approving_review_count": 0 },
  "restrictions": null
}
JSON

echo
echo "Done. Verify under Settings > Environments (prod shows 'Required reviewers')"
echo "and Settings > Branches (main is protected)."
