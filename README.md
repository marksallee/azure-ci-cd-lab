# Azure CI/CD lab: from feature branch to production

![CI/CD on Azure explained: a change flows from a feature branch through checks, one image build, an image scan, dev, staging, an approval gate and prod](docs/pipeline-diagram.svg)

## What this is

- A working pipeline that ships a small .NET app to Azure, safely and repeatably
- Built with GitHub Actions, Terraform and Azure Container Apps
- The app is tiny on purpose, so the pipeline is the interesting part

## How a change travels

1. An engineer works on a **feature branch**. Tests and security scans run on every push.
2. A **pull request** is the only way into `main`, and it needs all checks green.
3. After the merge, the pipeline **builds one container image** and scans it.
4. That same image goes to **dev**, then **staging** (with extra integration tests).
5. A person **approves**, and only then does it go to **prod**.

The image is never rebuilt, so what passed in staging is exactly what runs in prod.

## What it shows

- **Review before merge:** protected `main`, required checks, code owners
- **Security scans:** secrets, dependencies, Terraform, workflow files, the container image, and CodeQL
- **Build once, promote:** one image digest moves through every environment
- **Approval gate:** prod waits for a person, and only `main` can deploy
- **No stored passwords:** GitHub logs in to Azure with short-lived OIDC tokens
- **Least privilege:** the pipeline can change one resource group only
- **Infrastructure as code:** Terraform builds the platform once, the pipeline ships the app
- **Low cost:** scale to zero, a budget alert, and one command to tear it all down

## Try it (no cloud account needed)

- Run `scripts/local-check.sh` for unit tests, an image build, and the pipeline's smoke tests
- Run `scripts/security-scan.sh all` for the security scans
- Push to GitHub and the checks run free on a public repo
- Until `ENABLE_AZURE` is set, the pipeline runs in **dry-run** mode: every stage and the approval gate run, but nothing is deployed
- Full setup and teardown steps: [docs/SETUP.md](docs/SETUP.md)

## What's in the repo

- `app/`: the .NET service (`/healthz`, `/version`) and its tests
- `Dockerfile`: multi-stage build, small non-root runtime image
- `infra/`: Terraform for the Container Apps platform
- `.github/workflows/`: CI, security scans, CodeQL, the deploy pipeline, and one reusable deploy job
- `.github/CODEOWNERS`: who must review pipeline and infrastructure changes
- `.trivyignore`: temporary vulnerability exceptions, each with a reason, owner and expiry date
- `scripts/`: local checks, security scans, smoke tests, Azure and GitHub setup, teardown
- `docs/`: [setup](docs/SETUP.md), [roles and permissions](docs/ROLES.md), [screenshots](docs/SCREENSHOTS.md)
- `docs/diagram/`: the script that generates the diagram above
- `extras/`: optional bonus, an on-prem runner on Proxmox

## Why it's built this way

- **Container Apps:** no servers or clusters to run, and it scales to zero
- **Terraform for the platform, a CLI command for deploys:** the platform rarely changes, the app changes constantly
- **OIDC:** nothing to rotate or leak
- **Approval on the environment, not in YAML:** one place to set reviewers, and it can't be edited away in a workflow file
- **One deploy per environment at a time:** a concurrency group stops two runs colliding
- **Expiring exceptions:** an unfixable finding is allowed until a set date, then the scan blocks again
- **One shared Azure environment:** keeps cost and complexity down

## Known limits and next steps

- One Azure identity for all three environments. A real team would use one each, ideally in separate subscriptions.
- Terraform state is local. A team would use remote state with locking.
- Prod approval allows self-review (one-person lab). A team would turn on "prevent self-review".
- No image signing or automatic rollback yet. Actions are pinned by tag, not commit SHA.
- Deploys are serialized but not ordered, so a slow older run could still land after a newer one.

## Status

- **Working:** the full pipeline in dry-run mode, plus branch protection and all security scans
- **Verified live on Azure:** one run deployed the same image to dev, staging and, after approval, prod. `/version` reported the same commit in all three. See the [screenshots](docs/SCREENSHOTS.md).
- **Right now:** the Azure resources are torn down to avoid cost, so the pipeline runs in dry-run mode
