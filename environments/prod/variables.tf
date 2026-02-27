variable "aws_region" { type = string }
variable "aws_account_id" { type = string }
variable "project_name" { type = string }
variable "environment" { type = string }
variable "vpc_cidr" { type = string }
variable "az_count" { type = number }
variable "root_domain" { type = string }
variable "frontend_domain" { type = string }
variable "frontend_san_domains" { type = list(string); default = [] }
variable "api_domain" { type = string; default = "" }
variable "postgres_engine_version" { type = string }
variable "postgres_major_version" { type = string }
variable "rds_instance_class" { type = string }
variable "rds_allocated_storage_gb" { type = number }
variable "rds_max_allocated_storage_gb" { type = number }
variable "db_name" { type = string }
variable "db_master_username" { type = string; sensitive = true }
variable "container_image_uri" { type = string }
variable "container_port" { type = number }
variable "app_runner_cpu" { type = string; default = "1024" }
variable "app_runner_memory" { type = string; default = "2048" }
variable "app_runner_min_instances" { type = number; default = 2 }
variable "app_runner_max_instances" { type = number; default = 25 }
variable "app_runner_max_concurrency" { type = number; default = 100 }
variable "cloudfront_price_class" { type = string; default = "PriceClass_All" }
variable "app_env_vars" { type = map(string); default = {} }
variable "app_secrets" { type = map(string); sensitive = true; default = {} }
variable "alarm_sns_topic_arns" { type = list(string); default = [] }
