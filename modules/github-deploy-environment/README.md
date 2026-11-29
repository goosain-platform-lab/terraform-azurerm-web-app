# github-deploy-environment

Sets the deploy identity's details as variables on an app repository's GitHub Environment, for the approved deployment pipeline to read.

- **The platform owns the Environment.** `platform-iac-template` creates `nonprod`, `training` and `prod` for each repository that deploys: `main` only, no admin bypass, a platform owner's approval for prod. This module never changes those rules, so the workload's Terraform can't widen who or what deploys.
- **Variables, never secrets:** for example the web-app module's `deployment_variables` (`AZURE_CLIENT_ID`, `AZURE_TENANT_ID`, `AZURE_SUBSCRIPTION_ID`, `WEB_APP_NAME`, `API_APP_NAME`). Without the approved pipeline's OIDC token they open nothing. Names that look like a credential are refused.
- **Upgrading:** earlier versions created the Environment here. `removed` blocks stop managing it without deleting it; the platform then adopts it.

The provider needs **Environments** (read and write) on the app repository, for its variables.

```hcl
module "github_environment" {
  source = "github.com/goosain-platform-lab/terraform-azurerm-web-app//modules/github-deploy-environment"

  repository            = "notes-app"
  environment           = module.web_app.deploy_environment
  environment_variables = module.web_app.deployment_variables
}
```

Tests: `terraform test` in this folder (mocked provider, no token needed).
