# Roles and permissions

Two roles, with different powers. The goal is that everyone gets the same,
predictable access, and that nobody can change how code reaches production just by
having write access to the repository.

| | Developers | DevOps engineers |
|---|---|---|
| Push feature branches, open pull requests | yes | yes |
| Change application code (`app/`) | yes, reviewed by a developer | yes |
| Change the pipeline, Terraform, scripts, Dockerfile | needs DevOps approval | yes |
| Merge to `main` | only with passing checks | only with passing checks |
| Approve a deploy to prod | no | yes, but never their own change |
| Change branch rules and environments | no | yes |

## How each rule is enforced

| Rule | Where it lives | File or setting |
|---|---|---|
| DevOps must review pipeline and infrastructure changes | CODEOWNERS plus "require review from code owners" | `.github/CODEOWNERS`, `TEAM_MODE=true` in `scripts/configure-github.sh` |
| Nothing merges unless tests and scans pass | Required status checks on `main` | `scripts/configure-github.sh` |
| Only `main` can deploy to dev, staging or prod | Environment deployment branch policy | `scripts/configure-github.sh` |
| A person approves before prod, never the author | Environment required reviewers and "prevent self-review" | `scripts/configure-github.sh` |
| Accepting a known vulnerability needs a reason, an owner and an expiry date | `.trivyignore` with `exp:` dates, owned by DevOps | `.trivyignore`, `.github/CODEOWNERS` |
| Two deploys cannot hit one environment at once | Concurrency group per environment | `.github/workflows/_deploy.yml` |
| The pipeline can only change one Azure resource group | Azure RBAC role on that resource group | `scripts/bootstrap-azure.sh` |

## What this lab cannot show alone

- **Real teams.** CODEOWNERS and required reviews need at least two people. In this
  one-person lab every role points at the same account, and `TEAM_MODE` is off,
  because you cannot approve your own pull request. In an organization, point
  CODEOWNERS at teams (`@your-org/developers`, `@your-org/devops`) and run
  `TEAM_MODE=true scripts/configure-github.sh <owner>/<repo>`.
- **Azure access for people.** The same idea applies in Azure: give people access
  through Entra **groups** with an RBAC role on a resource group, never one person
  at a time. That keeps permissions consistent as people join and leave.
- **Who can bypass.** In an organization, use rulesets and allow only the DevOps
  team to bypass them.

## Common mistakes this avoids

- Access granted to individuals, one by one, so no two people have quite the same rights.
- A developer editing the workflow so their own change deploys without the usual checks.
- Everyone able to approve prod, including whoever wrote the change.
