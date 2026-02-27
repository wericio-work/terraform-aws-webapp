variable "project_name" {
  description = "Project name prefix"
  type        = string
}

variable "environment" {
  description = "Deployment environment"
  type        = string
}

variable "root_domain" {
  description = "Root domain for the Route53 hosted zone (e.g. example.com)"
  type        = string
}

variable "domain_name" {
  description = "Full domain name for the frontend (e.g. app.example.com or example.com)"
  type        = string
}

variable "subject_alternative_names" {
  description = "Additional SANs for the CloudFront certificate (e.g. www.example.com)"
  type        = list(string)
  default     = []
}

variable "api_domain_name" {
  description = "Full domain for the API/backend (e.g. api.example.com). Leave empty to skip."
  type        = string
  default     = ""
}

variable "api_subject_alternative_names" {
  description = "SANs for the regional/API ACM certificate"
  type        = list(string)
  default     = []
}

variable "create_regional_certificate" {
  description = "Create a regional ACM certificate for the API domain"
  type        = bool
  default     = false
}

variable "cloudfront_domain_name" {
  description = "CloudFront distribution domain name (from frontend module output)"
  type        = string
  default     = ""
}

variable "cloudfront_hosted_zone_id" {
  description = "CloudFront hosted zone ID (from frontend module output)"
  type        = string
  default     = "Z2FDTNDATAQYW2" # CloudFront global hosted zone ID
}

variable "app_runner_domain" {
  description = "App Runner service URL (from app-runner module output, without https://)"
  type        = string
  default     = ""
}

variable "app_runner_validation_records" {
  description = "DNS validation records for App Runner custom domain (from app-runner module output)"
  type = list(object({
    name  = string
    type  = string
    value = string
  }))
  default = []
}

variable "enable_health_checks" {
  description = "Create Route53 health checks for the frontend"
  type        = bool
  default     = false
}
