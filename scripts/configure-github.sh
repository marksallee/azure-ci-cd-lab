#!/usr/bin/env bash
# Configures the GitHub side: environments, the prod approval gate, and
# branch protection for main. Run it yourself: it changes repo settings but
# pushes no code.
#   usage: scripts/configure-github.sh <owner/repo>
#          TEAM_MODE=true scripts/configure-github.sh <owner/repo>
#
# TEAM_MODE=true is for a real team (two or more people with different roles). It
# requires an approving review from the owners listed in .github/CODEOWNERS before
# anything merges, and stops people approving their own prod deployment. Leave it
# off in a one-person lab: you cannot approve your own pull request, so it would
# block every merge.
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

TEAM_MODE="${TEAM_MODE:-false}"
echo ">> Team mode: $TEAM_MODE"

echo ">> Repo variables"
if [ -n "${AZURE_CLIENT_ID:-}" ] && [ -n "${AZURE_TENANT_ID:-}" ] && [ -n "${AZURE_SUBSCRIPTION_ID:-}" ] && [ "${CONFIRM_LIVE:-}" != "yes" ]; then
  echo "STOP: AZURE_* variables are exported, which would switch the pipeline to REAL" >&2
  echo "Azure deployments. If that is what you want, run again with CONFIRM_LIVE=yes." >&2
  echo "Otherwise: unset AZURE_CLIENT_ID AZURE_TENANT_ID AZURE_SUBSCRIPTION_ID" >&2
  exit 1
fi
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
# prod: the manual approval gate. prevent_self_review stays false only in a
# one-person lab; TEAM_MODE=true turns it on so nobody approves their own change.
create_env prod    "{\"prevent_self_review\":${TEAM_MODE},\"reviewers\":[{\"type\":\"User\",\"id\":$REVIEWER_ID}],$BRANCH_POLICY}"

echo ">> Branch protection on main (pull request + passing checks required)"
if [ "$TEAM_MODE" = "true" ]; then
  # one approval, and it must come from the owners in .github/CODEOWNERS
  REVIEWS='{ "required_approving_review_count": 1, "require_code_owner_reviews": true }'
else
  REVIEWS='{ "required_approving_review_count": 0 }'
fi
gh api --method PUT "repos/$REPO/branches/main/protection" --input - >/dev/null <<JSON
{
  "required_status_checks": { "strict": false, "contexts": ["test", "terraform-validate", "docker-build", "secret-scan", "dependency-scan", "iac-scan", "workflow-lint", "codeql-csharp", "codeql-actions"] },
  "enforce_admins": false,
  "required_pull_request_reviews": ${REVIEWS},
  "restrictions": null
}
JSON

echo
echo "Done. Verify under Settings > Environments (prod shows 'Required reviewers')"
echo "and Settings > Branches (main is protected)."
