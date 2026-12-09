# Azure CI/CD lab: from feature branch to production

![CI/CD on Azure explained: a change flows from a feature branch through checks, one image build, an image scan, dev, staging, an approval gate and prod](docs/pipeline-diagram.svg)

## The scenario

A company keeps all of its code in one central repository (a monolith). Engineers
work on their own feature branches. This lab builds the pipeline that makes
shipping safe and repeatable:

- Every push to a **feature branch** is tested automatically.
- A change can only reach `main` through a **pull request** whose checks pass.
- After the merge, the app is built **once** and moved through **dev → staging → prod** on Azure.
- Staging runs **integration tests**, and prod waits for an **engineer to approve**.

The sample app is deliberately tiny, so the pipeline is the interesting part. On
Azure it runs as a container (Azure Container Apps), so there are no servers to patch.

## How a change travels

```mermaid
flowchart LR
    eng(["👩‍💻 Engineer<br/>commits to feature branch"])

    subgraph ci ["CI on the feature branch"]
        direction TB
        t1{{"✅ Unit tests"}}
        t2{{"🔎 Terraform validate"}}
        t3{{"🐳 Docker build"}}
    end

    pr{{"🔀 Pull request<br/>checks must pass"}}

    subgraph cd ["Pipeline after merge to main"]
        direction LR
        build["📦 Build one image"] --> dev["🧪 Dev"]
        dev --> stg["🔍 Staging<br/>+ integration tests"]
        stg --> gate{{"🙋 Engineer<br/>approves?"}}
        gate -- "yes" --> prod["🚀 Prod"]
    end

    eng --> ci --> pr --> build
```

1. An engineer pushes to a **feature branch**. CI runs in parallel: unit tests, Terraform validation, a Docker build, and four **security scans** (secrets, vulnerable dependencies, Terraform misconfigurations, workflow lint) and CodeQL.
2. The engineer opens a **pull request**. `main` is protected: it cannot be merged until the checks are green.
3. After the merge, the pipeline **builds one container image** and stores it in a registry.
4. The image is **scanned for vulnerabilities**; a fixable HIGH or CRITICAL finding stops the pipeline. Then that exact image is deployed to **dev**, then **staging**. Each deploy is followed by a check that the right build is running, and staging adds integration tests.
5. The pipeline **pauses for an engineer's approval**. Only then is the same image deployed to **prod**.

The same image is promoted at every stage and never rebuilt, so what passed in
staging is exactly what runs in prod.

## What it demonstrates

- **Branching and review:** feature branches, required status checks, a protected `main`
- **Security scanning:** secrets (full git history), NuGet dependencies, Terraform, workflow files, the container image, and CodeQL static analysis of the C# code and of the pipeline itself, all blocking, plus weekly scheduled scans for newly published vulnerabilities
- **Build once, promote the artifact:** one immutable image digest travels through every environment
- **GitHub environments:** a required-reviewer approval gate on prod, and deployments limited to `main`
- **Passwordless Azure login:** GitHub Actions authenticates through OIDC and an Entra federated credential, with no stored secret
- **Least privilege:** the pipeline's identity can only change one resource group
- **Infrastructure as code:** Terraform creates the shared platform once, and the pipeline only ships the app
- **Cost control:** free account, scale to zero, a budget alert, and one command to tear it all down

## Repository layout

| Path | Purpose |
|---|---|
| `app/` | Small .NET (ASP.NET Core) service with `/healthz` and `/version`: `src/` is the app, `tests/` holds the xUnit tests |
| `Dockerfile` | Multi-stage build (SDK image to build, slim runtime image to run), non-root |
| `infra/` | Terraform: one resource group's worth of platform, with a Container App each for dev, staging and prod |
| `.github/workflows/ci.yml` | Test, build and validation checks on feature branches (required checks for `main`) |
| `.github/workflows/security.yml` | Secret, dependency, Terraform and workflow-lint scans on feature branches, and weekly on a schedule |
| `.github/workflows/codeql.yml` | CodeQL static analysis of the C# code and the workflow files; results appear under Security > Code scanning |
| `.github/workflows/pipeline.yml` | After merge: test, build, dev, staging, prod |
| `.github/workflows/_deploy.yml` | The one reusable deploy job used for all three environments |
| `.trivyignore` | Time-limited vulnerability exceptions for the image scan (each has a reason, owner and expiry date) |
| `scripts/` | Local checks, security scans (`security-scan.sh`), smoke tests, one-time Azure and GitHub setup, teardown |
| `docs/SETUP.md` | Step-by-step setup and teardown |
| `.github/CODEOWNERS` | Who must review changes to which files (application code versus pipeline and infrastructure) |
| `docs/ROLES.md` | The Developers versus DevOps model: who can do what, and which setting enforces each rule |
| `docs/pipeline-diagram.svg` | The diagram at the top of this page. Edit and regenerate it with `python3 docs/diagram/build_diagram.py` |
| `docs/SCREENSHOTS.md` | Screenshots from a live run on Azure: the approval gate, prod deploy, resources, and version check |
| `extras/` | Optional bonus material (an on-prem runner on Proxmox) |

## Quick start (no cloud account needed)

```bash
scripts/local-check.sh      # unit tests, image build, and the same smoke/integration tests the pipeline runs
```

Push to GitHub and CI runs for free on a public repo. Until you enable Azure
(`ENABLE_AZURE`), the pipeline runs in **dry-run** mode: every stage, including
the prod approval gate, executes but nothing is deployed. See
[docs/SETUP.md](docs/SETUP.md).

## Design decisions

- **Why Container Apps:** consumption pricing, scale to zero, and no cluster to operate, so the focus stays on the pipeline.
- **Why the platform is Terraform and the deploy is a CLI command:** the platform (resource group contents, environment, apps) changes rarely and is created once. The app changes constantly, so the pipeline just points each Container App at the new image. Teams commonly split it this way.
- **Why OIDC:** the federated credential trusts only tokens for `repo:<owner>/<repo>:environment:<env>`. There is nothing to rotate or leak.
- **Why the gate lives on the environment:** the same job pauses in prod and runs straight through in dev. Reviewers and branch restrictions are configured in one place, not in YAML.
- **Why deploys are serialized per environment:** the deploy job is in a `deploy-<environment>` concurrency group, so two pipeline runs can never update the same Container App at once, and a deploy that is already running is never cancelled halfway. Dev, staging and prod have separate groups so they do not block each other.
- **Temporary exceptions:** a finding that cannot be fixed yet is listed in `.trivyignore` with an expiry date, a reason and an owner. After the date the scan blocks again. DevOps reviews every change to the file.
- **Why one shared environment:** three apps in one Container Apps environment and one resource group keeps cost and complexity down. A real company would separate prod into its own subscription.

## Known limitations and next steps

- One service principal with three federated credentials; a real team would use separate identities (and subscriptions) per environment.
- Terraform state is local. A team would use remote state with locking.
- The approval requires a review but allows self-approval (a one-person lab); with a team, enable "prevent self-review".
- No vulnerability scanning, image signing or automatic rollback yet, and actions are pinned by tag rather than commit SHA.
- Dev, staging and prod share an Azure environment and subscription.
- Concurrency groups serialize deploys but do not enforce commit order: a slow older run can still deploy after a newer one. A guard that skips a deploy when a newer commit is already running would close that gap.

## Status

- **Working:** feature-branch CI, branch protection on `main`, and the full
  pipeline in **dry-run mode**: test, build one image, dev, staging, the manual
  approval gate, and prod all run end to end without deploying anything.
- **Verified live on Azure:** one run built a single image and deployed that exact
  digest to dev, staging (with integration tests) and, after a manual approval,
  prod, all on Azure Container Apps using passwordless OIDC login. `/version` on all
  three environments reported the same commit SHA. See the
  [screenshots](docs/SCREENSHOTS.md).
