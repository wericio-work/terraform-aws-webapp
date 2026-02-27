################################################################################
# Production Environment — Root Module
# Full HA configuration: Multi-AZ RDS, 3 AZs, multiple NAT GWs,
# deletion protection, enhanced monitoring, and strict alarm thresholds.
################################################################################

terraform {
  required_version = ">= 1.6.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.6"
    }
  }
}

provider "aws" {
  region = var.aws_region

  default_tags {
    tags = {
      ManagedBy   = "Terraform"
      Environment = var.environment
      Project     = var.project_name
    }
  }
}

provider "aws" {
  alias  = "us_east_1"
  region = "us-east-1"

  default_tags {
    tags = {
      ManagedBy   = "Terraform"
      Environment = var.environment
      Project     = var.project_name
    }
  }
}

resource "random_password" "db_master" {
  length           = 32
  special          = true
  override_special = "!#$%&*()-_=+[]{}<>:?"
}

module "vpc" {
  source = "../../modules/vpc"

  project_name            = var.project_name
  environment             = var.environment
  aws_region              = var.aws_region
  vpc_cidr                = var.vpc_cidr
  az_count                = var.az_count
  single_nat_gateway      = false # One NAT GW per AZ for HA
  flow_log_retention_days = 90
}

module "secrets" {
  source = "../../modules/secrets"

  project_name   = var.project_name
  environment    = var.environment
  aws_account_id = var.aws_account_id

  db_username = var.db_master_username
  db_password = random_password.db_master.result
  db_host     = module.rds.db_host
  db_port     = module.rds.db_port
  db_name     = var.db_name

  app_secrets = var.app_secrets

  allowed_role_arns    = [module.app_runner.instance_role_arn]
  recovery_window_days = 30 # Full recovery window in prod
}

module "rds" {
  source = "../../modules/rds"

  project_name = var.project_name
  environment  = var.environment
  vpc_id       = module.vpc.vpc_id
  subnet_ids   = module.vpc.private_subnet_ids

  allowed_security_group_ids = [module.app_runner.security_group_id]

  postgres_engine_version      = var.postgres_engine_version
  postgres_major_version       = var.postgres_major_version
  instance_class               = var.rds_instance_class
  allocated_storage_gb         = var.rds_allocated_storage_gb
  max_allocated_storage_gb     = var.rds_max_allocated_storage_gb

  database_name   = var.db_name
  master_username = var.db_master_username
  master_password = random_password.db_master.result

  multi_az                     = true  # Multi-AZ for production HA
  backup_retention_days        = 30
  backup_window                = "02:00-03:00"
  maintenance_window           = "Sun:03:00-Sun:04:00"
  skip_final_snapshot          = false # Always keep final snapshot in prod
  deletion_protection          = true  # Prevent accidental deletion
  apply_immediately            = false # Only during maintenance window

  enhanced_monitoring_interval      = 15
  performance_insights_enabled      = true
  performance_insights_retention_days = 731 # 2 years (paid tier)

  slow_query_log_ms               = 500
  max_connections_alarm_threshold = 200

  alarm_sns_topic_arns = var.alarm_sns_topic_arns
}

module "dns" {
  source = "../../modules/dns"

  providers = {
    aws           = aws
    aws.us_east_1 = aws.us_east_1
  }

  project_name = var.project_name
  environment  = var.environment

  root_domain               = var.root_domain
  domain_name               = var.frontend_domain
  subject_alternative_names = var.frontend_san_domains

  api_domain_name             = var.api_domain
  create_regional_certificate = var.api_domain != ""

  cloudfront_domain_name    = module.frontend.cloudfront_domain_name
  cloudfront_hosted_zone_id = module.frontend.cloudfront_hosted_zone_id

  app_runner_domain             = module.app_runner.service_url
  app_runner_validation_records = module.app_runner.custom_domain_validation_records

  enable_health_checks = true
}

module "frontend" {
  source = "../../modules/frontend"

  project_name   = var.project_name
  environment    = var.environment
  aws_account_id = var.aws_account_id

  domain_name         = var.frontend_domain
  acm_certificate_arn = module.dns.cloudfront_certificate_arn
  api_origin_domain   = module.app_runner.service_url

  cloudfront_price_class    = var.cloudfront_price_class
  access_log_retention_days = 90
}

module "app_runner" {
  source = "../../modules/app-runner"

  project_name       = var.project_name
  environment        = var.environment
  vpc_id             = module.vpc.vpc_id
  private_subnet_ids = module.vpc.private_subnet_ids

  container_image_uri = var.container_image_uri
  container_port      = var.container_port

  cpu    = var.app_runner_cpu
  memory = var.app_runner_memory

  min_instances   = var.app_runner_min_instances
  max_instances   = var.app_runner_max_instances
  max_concurrency = var.app_runner_max_concurrency

  environment_variables = merge(var.app_env_vars, {
    ENVIRONMENT = var.environment
    LOG_LEVEL   = "warn"
  })

  secret_env_mappings = module.secrets.db_secret_env_mappings

  secrets_arns   = module.secrets.all_secret_arns
  s3_bucket_arns = [module.frontend.s3_bucket_arn]

  custom_domain       = var.api_domain
  auto_deploy_enabled = false # Manual deploys only in prod

  alarm_5xx_threshold        = 10
  alarm_latency_ms_threshold = 2000
  alarm_sns_topic_arns       = var.alarm_sns_topic_arns
}

################################################################################
# Outputs
################################################################################

output "frontend_url" {
  description = "Production frontend URL"
  value       = "https://${var.frontend_domain}"
}

output "api_url" {
  description = "Production API URL"
  value       = var.api_domain != "" ? "https://${var.api_domain}" : module.app_runner.service_https_url
}

output "cloudfront_distribution_id" {
  description = "CloudFront distribution ID"
  value       = module.frontend.cloudfront_distribution_id
}

output "s3_frontend_bucket" {
  description = "S3 bucket for frontend assets"
  value       = module.frontend.s3_bucket_id
}

output "rds_endpoint" {
  description = "RDS endpoint"
  value       = module.rds.db_endpoint
  sensitive   = true
}

output "nat_gateway_ips" {
  description = "NAT Gateway public IPs — add to external allowlists"
  value       = module.vpc.nat_gateway_public_ips
}

output "db_secret_arn" {
  description = "ARN of the database credentials secret"
  value       = module.secrets.db_secret_arn
}
