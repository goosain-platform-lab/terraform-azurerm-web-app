# The deploy identity's details, as variables on the app repository's GitHub
# Environment. The platform creates the Environment itself, with its rules
# (main only, no admin bypass, reviewers on prod), so this module never
# changes who or what can deploy: it only says where to deploy to.
resource "github_actions_environment_variable" "this" {
  for_each = var.environment_variables

  repository    = var.repository
  environment   = var.environment
  variable_name = each.key
  value         = each.value
}

# Earlier versions created the Environment and its branch policy here. The
# platform owns them now: stop managing them without deleting them.
removed {
  from = github_repository_environment.this

  lifecycle {
    destroy = false
  }
}

removed {
  from = github_repository_environment_deployment_policy.branch

  lifecycle {
    destroy = false
  }
}
