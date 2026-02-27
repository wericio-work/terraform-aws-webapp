variable "project_name" {
  description = "Project name prefix"
  type        = string
}

variable "environment" {
  description = "Deployment environment"
  type        = string
}

variable "aws_account_id" {
  description = "AWS account ID for KMS key policy"
  type        = string
}

variable "db_username" {
  description = "Database master username"
  type        = string
  sensitive   = true
}

variable "db_password" {
  description = "Database master password"
  type        = string
  sensitive   = true
}

variable "db_host" {
  description = "Database host"
  type        = string
}

variable "db_port" {
  description = "Database port"
  type        = number
  default     = 5432
}

variable "db_name" {
  description = "Database name"
  type        = string
}

variable "app_secrets" {
  description = "Key/value map of application-level secrets (JWT secret, API keys, etc.)"
  type        = map(string)
  sensitive   = true
  default     = {}
}

variable "custom_secrets" {
  description = "Map of additional secrets to create. Key = secret name suffix, value = {description, value}."
  type = map(object({
    description = string
    value       = string
  }))
  sensitive = true
  default   = {}
}

variable "allowed_role_arns" {
  description = "IAM role ARNs allowed to read secrets (enforced via resource policy)"
  type        = list(string)
  default     = []
}

variable "recovery_window_days" {
  description = "Days before a deleted secret is permanently removed (0 = force delete, 7-30 for recovery window)"
  type        = number
  default     = 7

  validation {
    condition     = var.recovery_window_days == 0 || (var.recovery_window_days >= 7 && var.recovery_window_days <= 30)
    error_message = "recovery_window_days must be 0 (force delete) or between 7 and 30."
  }
}
