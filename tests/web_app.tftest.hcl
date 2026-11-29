# Unit tests against a mocked azurerm provider: no Azure credentials, nothing
# created. Plan runs check what is configured; apply runs also check values
# Azure would compute (IDs, principal IDs), which the mock makes up. The
# provider still validates resource IDs passed between resources, so those
# get realistic values here.
mock_provider "azurerm" {
  mock_data "azurerm_client_config" {
    defaults = {
      tenant_id       = "11111111-1111-1111-1111-111111111111"
      subscription_id = "22222222-2222-2222-2222-222222222222"
    }
  }

  mock_resource "azurerm_service_plan" {
    defaults = {
      id = "/subscriptions/22222222-2222-2222-2222-222222222222/resourceGroups/rg-notes-lab-zan/providers/Microsoft.Web/serverFarms/asp-notes-lab-zan"
    }
  }

  mock_resource "azurerm_user_assigned_identity" {
    defaults = {
      id           = "/subscriptions/22222222-2222-2222-2222-222222222222/resourceGroups/rg-notes-lab-zan/providers/Microsoft.ManagedIdentity/userAssignedIdentities/id-notes-deploy-lab-zan"
      client_id    = "44444444-4444-4444-4444-444444444444"
      principal_id = "55555555-5555-5555-5555-555555555555"
    }
  }

  mock_resource "azurerm_key_vault" {
    defaults = {
      id = "/subscriptions/22222222-2222-2222-2222-222222222222/resourceGroups/rg-notes-lab-zan/providers/Microsoft.KeyVault/vaults/kv-notes-lab-zan"
    }
  }

  mock_resource "azurerm_application_insights" {
    defaults = {
      id = "/subscriptions/22222222-2222-2222-2222-222222222222/resourceGroups/rg-notes-lab-zan/providers/Microsoft.Insights/components/appi-notes-lab-zan"
    }
  }
}

# The two sites get different IDs, so a test can tell their grants apart.
override_resource {
  target = azurerm_linux_web_app.web
  values = {
    id = "/subscriptions/22222222-2222-2222-2222-222222222222/resourceGroups/rg-notes-lab-zan/providers/Microsoft.Web/sites/app-notes-web-lab-zan"
  }
}

override_resource {
  target = azurerm_linux_web_app.api
  values = {
    id = "/subscriptions/22222222-2222-2222-2222-222222222222/resourceGroups/rg-notes-lab-zan/providers/Microsoft.Web/sites/app-notes-api-lab-zan"
    # A nested block's mocked values are one object, applied to each instance.
    identity = {
      principal_id = "66666666-6666-6666-6666-666666666666"
      tenant_id    = "11111111-1111-1111-1111-111111111111"
    }
  }
}

variables {
  workload                   = "notes"
  location                   = "southafricanorth"
  resource_group_name        = "rg-notes-lab-zan"
  log_analytics_workspace_id = "/subscriptions/22222222-2222-2222-2222-222222222222/resourceGroups/rg-notes-lab-zan/providers/Microsoft.OperationalInsights/workspaces/log-notes-lab-zan"

  deploy = {
    github_repository = "example-org/notes-app"
  }
}

run "names_follow_the_convention" {
  command = plan

  assert {
    condition = (
      azurerm_service_plan.this.name == "asp-notes-lab-zan" &&
      azurerm_linux_web_app.web.name == "app-notes-web-lab-zan" &&
      azurerm_linux_web_app.api.name == "app-notes-api-lab-zan" &&
      azurerm_key_vault.this.name == "kv-notes-lab-zan" &&
      azurerm_user_assigned_identity.deploy.name == "id-notes-deploy-lab-zan" &&
      azurerm_application_insights.this.name == "appi-notes-lab-zan"
    )
    error_message = "Names must follow <type>-<workload>-<environment>-<region>."
  }
}

run "basic_auth_ftp_and_plain_http_are_off" {
  command = plan

  assert {
    condition = alltrue([
      for site in [azurerm_linux_web_app.web, azurerm_linux_web_app.api] :
      !site.ftp_publish_basic_authentication_enabled &&
      !site.webdeploy_publish_basic_authentication_enabled &&
      site.https_only &&
      site.site_config[0].ftps_state == "Disabled" &&
      site.site_config[0].minimum_tls_version == "1.2" &&
      site.site_config[0].scm_minimum_tls_version == "1.2"
    ])
    error_message = "Both sites must refuse basic authentication, FTP, plain HTTP and TLS below 1.2."
  }
}

run "secrets_are_key_vault_references_on_the_api_only" {
  command = plan

  variables {
    api_key_vault_secrets = { "Payments__ApiKey" = "payments-api-key" }
  }

  assert {
    condition     = azurerm_linux_web_app.api.app_settings["Payments__ApiKey"] == "@Microsoft.KeyVault(VaultName=kv-notes-lab-zan;SecretName=payments-api-key)"
    error_message = "A secret setting must be a Key Vault reference to this app's vault, never a value."
  }

  assert {
    condition     = !contains(try(keys(azurerm_linux_web_app.web.app_settings), []), "Payments__ApiKey")
    error_message = "The front end must not get the API's secret settings."
  }

  assert {
    condition     = azurerm_key_vault.this.rbac_authorization_enabled && azurerm_role_assignment.api_secrets_user.role_definition_name == "Key Vault Secrets User"
    error_message = "The vault must use RBAC, and the API must only be able to read secrets."
  }
}

run "blob_storage_settings_use_double_underscores" {
  command = plan

  variables {
    api_blob_storage = {
      account_name   = "stnotesdata"
      container_name = "documents"
      path_prefix    = "notes/uploads"
    }
  }

  assert {
    condition = (
      azurerm_linux_web_app.api.app_settings["BlobStorage__AccountName"] == "stnotesdata" &&
      azurerm_linux_web_app.api.app_settings["BlobStorage__ContainerName"] == "documents" &&
      azurerm_linux_web_app.api.app_settings["BlobStorage__PathPrefix"] == "notes/uploads"
    )
    error_message = "Blob storage must arrive as BlobStorage__* settings, which ASP.NET Core reads as BlobStorage:*."
  }
}

run "rejects_hand_written_blob_settings" {
  command = plan

  variables {
    api_app_settings = { "BlobStorage_PathPrefix" = "notes" }
  }

  expect_failures = [var.api_app_settings]
}

run "rejects_a_setting_that_is_both_plain_and_secret" {
  command = plan

  variables {
    api_app_settings      = { "Payments__ApiKey" = "not-a-secret-any-more" }
    api_key_vault_secrets = { "Payments__ApiKey" = "payments-api-key" }
  }

  expect_failures = [var.api_key_vault_secrets]
}

run "deploy_identity_trusts_only_the_approved_pipeline" {
  command = plan

  assert {
    condition = (
      azurerm_federated_identity_credential.github.issuer == "https://token.actions.githubusercontent.com" &&
      azurerm_federated_identity_credential.github.subject == "repo:example-org/notes-app:environment:lab:job_workflow_ref:example-org/platform-workflows/.github/workflows/deploy-azure-web-app.yml@refs/heads/main" &&
      azurerm_federated_identity_credential.github.name == "github-lab"
    )
    error_message = "The deploy identity must trust only the approved pipeline on main, from the app repository's Environment."
  }
}

run "the_deploy_environment_and_workflow_can_be_named" {
  command = plan

  variables {
    deploy = {
      github_repository = "example-org/notes-app"
      environment       = "prod"
      approved_workflow = "platform-workflows/.github/workflows/deploy-azure-web-app-v2.yml"
    }
  }

  assert {
    condition     = azurerm_federated_identity_credential.github.subject == "repo:example-org/notes-app:environment:prod:job_workflow_ref:example-org/platform-workflows/.github/workflows/deploy-azure-web-app-v2.yml@refs/heads/main"
    error_message = "The subject must follow the Environment and the approved workflow it is given."
  }
}

run "rejects_an_approved_workflow_pinned_to_a_ref" {
  command = plan

  variables {
    deploy = {
      github_repository = "example-org/notes-app"
      approved_workflow = "platform-workflows/.github/workflows/deploy-azure-web-app.yml@v1"
    }
  }

  expect_failures = [var.deploy]
}

run "the_api_is_public_unless_given_a_private_endpoint" {
  command = plan

  assert {
    condition     = azurerm_linux_web_app.api.public_network_access_enabled && length(azurerm_private_endpoint.api) == 0
    error_message = "Without api_private_endpoint the API stays public, with no private endpoint."
  }
}

run "a_private_endpoint_closes_the_backend" {
  command = plan

  variables {
    api_private_endpoint = {
      subnet_id           = "/subscriptions/22222222-2222-2222-2222-222222222222/resourceGroups/rg-net/providers/Microsoft.Network/virtualNetworks/vnet-notes/subnets/snet-pe"
      private_dns_zone_id = "/subscriptions/22222222-2222-2222-2222-222222222222/resourceGroups/rg-net/providers/Microsoft.Network/privateDnsZones/privatelink.azurewebsites.net"
    }
  }

  assert {
    condition = (
      !azurerm_linux_web_app.api.public_network_access_enabled &&
      azurerm_private_endpoint.api[0].name == "pep-notes-api-lab-zan" &&
      join(",", azurerm_private_endpoint.api[0].private_service_connection[0].subresource_names) == "sites" &&
      length(azurerm_private_endpoint.api[0].private_dns_zone_group) == 1
    )
    error_message = "With api_private_endpoint the API must refuse public traffic and be reachable, deployments included, through its private endpoint only."
  }

  assert {
    condition     = azurerm_linux_web_app.web.public_network_access_enabled
    error_message = "The front end stays public: only the backend is closed."
  }
}

run "rejects_a_dns_zone_that_is_not_privatelink_azurewebsites" {
  command = plan

  variables {
    api_private_endpoint = {
      subnet_id           = "/subscriptions/22222222-2222-2222-2222-222222222222/resourceGroups/rg-net/providers/Microsoft.Network/virtualNetworks/vnet-notes/subnets/snet-pe"
      private_dns_zone_id = "/subscriptions/22222222-2222-2222-2222-222222222222/resourceGroups/rg-net/providers/Microsoft.Network/privateDnsZones/privatelink.vaultcore.azure.net"
    }
  }

  expect_failures = [var.api_private_endpoint]
}

run "deploy_identity_can_only_touch_its_own_sites" {
  command = apply

  assert {
    condition = (
      length(azurerm_role_assignment.deploy) == 2 &&
      azurerm_role_assignment.deploy["web"].scope == azurerm_linux_web_app.web.id &&
      azurerm_role_assignment.deploy["api"].scope == azurerm_linux_web_app.api.id &&
      alltrue([for grant in azurerm_role_assignment.deploy : grant.role_definition_name == "Website Contributor" && grant.principal_id == azurerm_user_assigned_identity.deploy.principal_id])
    )
    error_message = "The deploy identity must hold Website Contributor on the two sites and nothing broader."
  }

  assert {
    condition = (
      azurerm_role_assignment.api_secrets_user.principal_id == azurerm_linux_web_app.api.identity[0].principal_id &&
      azurerm_role_assignment.api_telemetry.principal_id == azurerm_linux_web_app.api.identity[0].principal_id
    )
    error_message = "Only the API's own identity reads secrets and sends telemetry."
  }

  assert {
    condition     = output.deployment_variables.AZURE_CLIENT_ID == azurerm_user_assigned_identity.deploy.client_id && output.deployment_variables.WEB_APP_NAME == "app-notes-web-lab-zan"
    error_message = "The workflow variables must name the deploy identity and the sites."
  }
}

run "vnet_integration_closes_the_vault_firewall" {
  command = plan

  variables {
    app_subnet_id               = "/subscriptions/22222222-2222-2222-2222-222222222222/resourceGroups/rg-net/providers/Microsoft.Network/virtualNetworks/vnet-notes/subnets/snet-app"
    key_vault_allowed_ip_ranges = ["203.0.113.10/32"]
  }

  assert {
    condition = (
      azurerm_key_vault.this.network_acls[0].default_action == "Deny" &&
      azurerm_linux_web_app.api.site_config[0].vnet_route_all_enabled &&
      azurerm_linux_web_app.web.site_config[0].vnet_route_all_enabled
    )
    error_message = "With a subnet, both sites route through it and the vault denies everything else."
  }
}

run "sql_is_entra_only" {
  command = plan

  variables {
    sql = {
      entra_admin_login     = "sql-admins"
      entra_admin_object_id = "33333333-3333-3333-3333-333333333333"
    }
  }

  assert {
    condition = (
      azurerm_mssql_server.this[0].azuread_administrator[0].azuread_authentication_only &&
      length(azurerm_mssql_firewall_rule.azure_services) == 1 &&
      length(azurerm_mssql_virtual_network_rule.app) == 0 &&
      contains(keys(azurerm_linux_web_app.api.app_settings), "ConnectionStrings__DefaultConnection")
    )
    error_message = "SQL must accept Entra ID sign-in only, and the API must get a passwordless connection string."
  }
}

run "rejects_a_vault_name_over_24_characters" {
  command = plan

  variables {
    workload      = "notebooks1"
    unique_suffix = "x1y2"
  }

  expect_failures = [azurerm_key_vault.this]
}
