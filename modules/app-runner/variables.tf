variable "project_name" {
  description = "Project name prefix"
  type        = string
}

variable "environment" {
  description = "Deployment environment"
  type        = string
}

variable "vpc_id" {
  description = "VPC ID for the VPC connector"
  type        = string
}

variable "private_subnet_ids" {
  description = "Private subnet IDs for the VPC connector"
  type        = list(string)
}

variable "container_image_uri" {
  description = "ECR image URI (e.g. 123456789.dkr.ecr.us-east-1.amazonaws.com/myapp:latest)"
  type        = string
}

variable "container_port" {
  description = "Port the container listens on"
  type        = number
  default     = 8080
}

variable "cpu" {
  description = "vCPU units for each instance (256|512|1024|2048|4096)"
  type        = string
  default     = "512"

  validation {
    condition     = contains(["256", "512", "1024", "2048", "4096"], var.cpu)
    error_message = "cpu must be one of: 256, 512, 1024, 2048, 4096."
  }
}

variable "memory" {
  description = "Memory in MB for each instance (512|1024|2048|3072|4096|6144|8192|10240|12288)"
  type        = string
  default     = "1024"
}

variable "min_instances" {
  description = "Minimum number of App Runner instances"
  type        = number
  default     = 1
}

variable "max_instances" {
  description = "Maximum number of App Runner instances"
  type        = number
  default     = 10
}

variable "max_concurrency" {
  description = "Maximum concurrent requests per instance before scaling out"
  type        = number
  default     = 100
}

variable "health_check_path" {
  description = "HTTP path for health checks"
  type        = string
  default     = "/health"
}

variable "environment_variables" {
  description = "Non-sensitive environment variables injected into the container"
  type        = map(string)
  default     = {}
}

variable "secret_env_mappings" {
  description = "Map of env var name => Secrets Manager ARN (or ARN:jsonKey) for sensitive values"
  type        = map(string)
  default     = {}
}

variable "secrets_arns" {
  description = "List of Secrets Manager ARNs the instance role is allowed to read"
  type        = list(string)
  default     = []
}

variable "s3_bucket_arns" {
  description = "List of S3 bucket ARNs the app needs access to"
  type        = list(string)
  default     = []
}

variable "auto_deploy_enabled" {
  description = "Automatically redeploy when a new image is pushed to ECR"
  type        = bool
  default     = true
}

variable "custom_domain" {
  description = "Custom domain for the App Runner service (leave empty to skip)"
  type        = string
  default     = ""
}

variable "alarm_5xx_threshold" {
  description = "Number of 5xx responses per minute before triggering an alarm"
  type        = number
  default     = 10
}

variable "alarm_latency_ms_threshold" {
  description = "p99 latency in milliseconds before triggering an alarm"
  type        = number
  default     = 2000
}

variable "alarm_sns_topic_arns" {
  description = "SNS topic ARNs to notify when alarms fire"
  type        = list(string)
  default     = []
}
