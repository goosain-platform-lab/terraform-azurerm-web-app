variable "repository" {
  description = "Name of the app repository (without the owner; the provider's owner is used)."
  type        = string
}

variable "environment" {
  description = "Name of the GitHub Environment, e.g. nonprod. The platform creates it (environments in platform.auto.tfvars); it must match the environment in the deploy identity's OIDC subject."
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9]+(-[a-z0-9]+)*$", var.environment))
    error_message = "environment is lower-case kebab-case, as the platform names Environments (nonprod, training, prod)."
  }
}

variable "environment_variables" {
  description = "Non-secret Environment variables for the deploy workflow, e.g. the web-app module's deployment_variables output."
  type        = map(string)
  default     = {}

  validation {
    condition     = alltrue([for name in keys(var.environment_variables) : can(regex("^[A-Z][A-Z0-9_]*$", name)) && !startswith(name, "GITHUB_")])
    error_message = "Variable names are UPPER_SNAKE_CASE and can't start with GITHUB_."
  }

  # Deployments sign in with OIDC: nothing that looks like a credential
  # belongs on the Environment, as a variable or a secret.
  validation {
    condition     = alltrue([for name in keys(var.environment_variables) : !can(regex("(SECRET|PASSWORD|PUBLISH_?PROFILE|CREDENTIALS)", name))])
    error_message = "Deployments sign in with OIDC only: no secret, password, publish profile or credentials on the Environment."
  }
}
