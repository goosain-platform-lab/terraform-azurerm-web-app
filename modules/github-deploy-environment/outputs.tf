output "environment" {
  description = "The Environment name, for the workflow's environment input."
  value       = var.environment
}

output "variables" {
  description = "The variable names set on the Environment."
  value       = sort(keys(github_actions_environment_variable.this))
}
