# Screenshots from a live run

These come from a real run of the pipeline on Azure Container Apps. The Azure
resources were deleted afterwards (see [SETUP.md](SETUP.md#5-teardown)), so the
URLs no longer resolve.

> **Note:** the live run used the original Python sample app. The sample app has
> since been replaced by a small .NET service with the same endpoints, and the
> pipeline, Terraform and smoke tests did not need to change. The screenshots show
> the pipeline behavior, which is the same for either app.

## 1. Prod waits for a person

After `test`, `build`, `deploy-dev` and `deploy-staging` all pass, the pipeline
stops at `deploy-prod`: "requested your review to deploy to prod". Nothing has
reached prod yet.

![Pipeline run waiting for approval before deploy-prod](images/01-prod-waiting-for-review.png)

## 2. The approval

The required reviewer is configured on the GitHub **prod environment**, not in the
workflow YAML, so editing the file can't bypass it. The approval is recorded with
who approved and when.

![Review pending deployments dialog with Approve and deploy button](images/02-review-pending-deployments.png)

## 3. Prod deploy completes

After approval, the same image that passed dev and staging is deployed to prod.
Logs show the passwordless Azure login (OIDC, no stored secret) and the smoke test
that confirms the app is healthy and running exactly this build. Integration tests
are skipped here because they run in staging.

![deploy-prod job succeeded](images/03-deploy-prod-complete.png)

## 4. What it created in Azure

One resource group holds the whole lab: a Container App each for dev, staging and
prod, a shared Container Apps environment, and a Log Analytics workspace. The
pipeline's identity can change only this resource group.

![Azure resource group rg-cicdlab with three Container Apps](images/04-azure-resource-group.png)

## 5. The deployed app reports its own version

The `/version` endpoint of the prod app returns the environment name and the commit
SHA it was built from. Comparing this value across dev, staging and prod is how the
lab shows that every environment runs the same build.

![JSON response from the prod app showing environment and version](images/05-prod-version-response.png)
