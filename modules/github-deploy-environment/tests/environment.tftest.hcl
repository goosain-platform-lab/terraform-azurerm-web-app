# Unit tests against a mocked GitHub provider: no token, nothing created.
mock_provider "github" {}

variables {
  repository  = "notes-app"
  environment = "nonprod"
  environment_variables = {
    AZURE_CLIENT_ID = "00000000-0000-0000-0000-000000000000"
    WEB_APP_NAME    = "app-notes-web-nonprod-zan"
  }
}

run "sets_the_variables_on_the_platforms_environment" {
  command = plan

  assert {
    condition = (
      toset(keys(github_actions_environment_variable.this)) == toset(["AZURE_CLIENT_ID", "WEB_APP_NAME"]) &&
      alltrue([for variable in github_actions_environment_variable.this : variable.environment == "nonprod" && variable.repository == "notes-app"])
    )
    error_message = "Every workflow variable must be set on the named Environment."
  }

  assert {
    condition     = join(",", output.variables) == "AZURE_CLIENT_ID,WEB_APP_NAME"
    error_message = "The output must list the variables set."
  }
}

run "rejects_github_prefixed_variables" {
  command = plan

  variables {
    environment_variables = { GITHUB_TOKEN_NAME = "x" }
  }

  expect_failures = [var.environment_variables]
}

run "rejects_anything_that_looks_like_a_credential" {
  command = plan

  variables {
    environment_variables = { AZURE_CLIENT_SECRET = "not-here" }
  }

  expect_failures = [var.environment_variables]
}

run "rejects_an_environment_name_the_platform_would_not_create" {
  command = plan

  variables {
    environment = "Prod"
  }

  expect_failures = [var.environment]
}
