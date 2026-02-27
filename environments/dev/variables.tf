################################################################################
# Variables — dev environment
# All values are provided via terraform.tfvars (not committed to git).
################################################################################

variable "aws_region" {
  description = "AWS region for this environment"
  type        = string
}

variable "aws_account_id" {
  description = "AWS account ID"
  type        = string
}

variable "project_name" {
  description = "Project name"
  type        = string
}

variable "environment" {
  description = "Environment name"
  type        = string
}

# ------- VPC -------

variable "vpc_cidr" {
  description = "VPC CIDR block"
  type        = string
}

variable "az_count" {
  description = "Number of Availability Zones"
  type        = number
}

# ------- DNS -------

variable "root_domain" {
  description = "Root DNS domain (must have a Route53 hosted zone)"
  type        = string
}

variable "frontend_domain" {
  description = "Frontend domain (e.g. dev.example.com)"
  type        = string
}

variable "frontend_san_domains" {
  description = "Additional SANs for the frontend certificate"
  type        = list(string)
  default     = []
}

variable "api_domain" {
  description = "API domain (e.g. api.dev.example.com)"
  type        = string
  default     = ""
}

# ------- RDS -------

variable "postgres_engine_version" {
  description = "PostgreSQL engine version"
  type        = string
}

variable "postgres_major_version" {
  description = "PostgreSQL major version (for parameter group family)"
  type        = string
}

variable "rds_instance_class" {
  description = "RDS instance class"
  type        = string
}

variable "rds_allocated_storage_gb" {
  description = "RDS initial storage in GB"
  type        = number
}

variable "rds_max_allocated_storage_gb" {
  description = "RDS max storage for autoscaling in GB"
  type        = number
}

variable "db_name" {
  description = "Database name"
  type        = string
}

variable "db_master_username" {
  description = "RDS master username"
  type        = string
  sensitive   = true
}

# ------- App Runner -------

variable "container_image_uri" {
  description = "ECR image URI for the backend"
  type        = string
}

variable "container_port" {
  description = "Port the container listens on"
  type        = number
}

variable "app_env_vars" {
  description = "Non-sensitive environment variables for the app"
  type        = map(string)
  default     = {}
}

# ------- Secrets -------

variable "app_secrets" {
  description = "Sensitive key/value pairs for Secrets Manager (JWT secret, API keys, etc.)"
  type        = map(string)
  sensitive   = true
  default     = {}
}
