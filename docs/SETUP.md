# Setup, demo and teardown

Nothing in this repo creates cloud resources or changes settings by itself:
each script is run by you. Steps 1 to 3 cost nothing. Step 4 uses Azure.

## 1. Free checks first (no accounts needed)

```bash
scripts/local-check.sh
```
It runs the unit tests, builds the image, starts it, and runs the same smoke and
integration tests the pipeline uses. Terraform syntax is checked by CI, or locally:
```bash
cd infra && terraform init -backend=false && terraform fmt -check && terraform validate
```

Run the security scans locally too (needs docker; nothing leaves your machine):
```bash
scripts/security-scan.sh all                      # secrets, dependencies, Terraform, workflow files
scripts/security-scan.sh image azure-ci-cd-lab:local   # the image built by local-check.sh
```

## 2. GitHub setup (dry-run mode)

1. Push the repo to GitHub. Make it **public**, or use GitHub Pro/Team: approval gates on private repos need a paid plan.
2. Configure environments, the prod approval gate, and branch protection:
   ```bash
   gh auth login
   scripts/configure-github.sh <owner>/<repo>
   ```
   With no Azure variables exported, this sets `ENABLE_AZURE=false`: the pipeline
   runs every stage and gate but **deploys nothing**.
3. The first run of `pipeline.yml` on `main` also builds the image and pushes it to
   GHCR. If the package is private, make it public (Package settings → Change
   visibility) so Azure can pull it later.

## 3. Demo the whole flow in dry-run mode

```bash
git switch -c feature/change-greeting
# edit app/src/Program.cs, then:
git commit -am "Change something small" && git push -u origin feature/change-greeting
gh pr create --fill
```
Watch the CI and security checks on the pull request. Merge it once they pass. Then open
the **Pipeline** run on `main`: test and build run, dev and staging pass in dry-run
mode, and prod pauses on **Review deployments**. Approve it to finish.

## 4. Optional: real deployments to Azure

This uses your free account credit. Do it in this order, and only with a budget alert set.

1. **Budget alert:** Cost Management → Budgets, for example $5/month with emails at 50% and 90%. A budget only alerts; it does not stop spending.
2. **Account:** sign in as an **owner-level** account: `az login`. Check that your subscription can use Container Apps in your region.
3. **Bootstrap:** creates the resource group, the Entra app with federated credentials, and Contributor on that one group.
   ```bash
   scripts/bootstrap-azure.sh <owner>/<repo>
   ```
4. **Platform:** creates the Container Apps environment, the log workspace and the three apps. Review the plan first.
   ```bash
   cd infra
   cp terraform.tfvars.example terraform.tfvars    # set initial_image to your GHCR image
   export ARM_SUBSCRIPTION_ID="$(az account show --query id -o tsv)"
   terraform init
   terraform plan
   terraform apply
   ```
5. **Switch the pipeline to live mode:** export the three `AZURE_*` values printed by the bootstrap script, then run `scripts/configure-github.sh <owner>/<repo>` again. It sets `ENABLE_AZURE=true`.
6. Merge another change. dev and staging deploy and are tested automatically, prod waits for approval, and each stage's page shows the deployed URL.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `AADSTS700213: No matching federated identity record found for presented assertion subject 'repo:<owner>@<id>/<repo>@<id>:environment:<env>'` | Newer GitHub repos put numeric owner and repo IDs in the OIDC subject. Azure only accepts an exact match | Register the credential with the exact subject from the error. `bootstrap-azure.sh` looks the IDs up with `gh`; set `OIDC_SUBJECT_PREFIX` to override |
| Federated credential subject shows only `nvironment:dev` | In **zsh**, `$VAR:environment` is parsed as a modifier (`:e`, the file extension) | Always write `${VAR}:environment:${env}` with braces |
| Deploy step fails with an authorization error right after login | A new role assignment can take a few minutes to take effect | Wait two or three minutes and re-run the failed jobs |
| First request to an app is slow | The app scales to zero and cold-starts | Expected; the smoke test waits up to ~5 minutes |

## 5. Teardown

```bash
scripts/teardown-azure.sh        # deletes the resource group and the Entra app
```
Then confirm with `az group list -o table` that `rg-cicdlab` is gone, and delete
the local `infra/terraform.tfstate*` files.

## Security notes

- The pipeline's Azure identity can change **only** `rg-cicdlab`, and only jobs bound to the `dev`, `staging` or `prod` GitHub environment can get a token for it.
- Never commit state files, `terraform.tfvars`, kubeconfigs or credentials; `.gitignore` excludes the common ones.
- Using a self-hosted runner (see `extras/`) on a public repo needs extra care: it executes workflow code.
