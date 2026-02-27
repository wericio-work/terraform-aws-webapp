variable "aws_region" {
  description = "AWS region for bootstrap resources"
  type        = string
  default     = "us-east-1"
}

variable "project_name" {
  description = "Project name used as a prefix for all resources"
  type        = string
}

variable "aws_account_id" {
  description = "AWS account ID (used to ensure globally unique S3 bucket name)"
  type        = string
}
