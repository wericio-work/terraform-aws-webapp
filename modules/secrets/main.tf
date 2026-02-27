################################################################################
# Secrets Manager Module
# Creates and manages application secrets with automatic rotation support,
# KMS encryption, and resource policies.
################################################################################

locals {
  secret_prefix = "${var.project_name}/${var.environment}"

  common_tags = {
    Environment = var.environment
    Project     = var.project_name
  }
}

################################################################################
# KMS Key for Secrets
################################################################################

resource "aws_kms_key" "secrets" {
  description             = "KMS key for Secrets Manager — ${var.project_name}/${var.environment}"
  deletion_window_in_days = 30
  enable_key_rotation     = true

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "EnableRootAccountAccess"
        Effect = "Allow"
        Principal = {
          AWS = "arn:aws:iam::${var.aws_account_id}:root"
        }
        Action   = "kms:*"
        Resource = "*"
      },
      {
        Sid    = "AllowSecretsManagerService"
        Effect = "Allow"
        Principal = {
          Service = "secretsmanager.amazonaws.com"
        }
        Action = [
          "kms:GenerateDataKey",
          "kms:Decrypt"
        ]
        Resource = "*"
      }
    ]
  })

  tags = merge(local.common_tags, {
    Name = "${var.project_name}-${var.environment}-secrets-kms"
  })
}

resource "aws_kms_alias" "secrets" {
  name          = "alias/${var.project_name}/${var.environment}/secrets"
  target_key_id = aws_kms_key.secrets.key_id
}

################################################################################
# Database Secret
################################################################################

resource "aws_secretsmanager_secret" "db" {
  name        = "${local.secret_prefix}/database"
  description = "Database credentials for ${var.project_name} ${var.environment}"
  kms_key_id  = aws_kms_key.secrets.arn

  recovery_window_in_days = var.recovery_window_days

  tags = merge(local.common_tags, {
    Name      = "${local.secret_prefix}/database"
    SecretFor = "rds"
  })
}

resource "aws_secretsmanager_secret_version" "db" {
  secret_id = aws_secretsmanager_secret.db.id

  secret_string = jsonencode({
    username = var.db_username
    password = var.db_password
    host     = var.db_host
    port     = var.db_port
    dbname   = var.db_name
    # Connection string for frameworks that expect a URL
    url = "postgresql://${var.db_username}:${var.db_password}@${var.db_host}:${var.db_port}/${var.db_name}?sslmode=require"
  })

  lifecycle {
    # Prevent Terraform from resetting manually rotated passwords
    ignore_changes = [secret_string]
  }
}

################################################################################
# Application Secret (API keys, JWT secrets, etc.)
################################################################################

resource "aws_secretsmanager_secret" "app" {
  name        = "${local.secret_prefix}/app"
  description = "Application secrets for ${var.project_name} ${var.environment}"
  kms_key_id  = aws_kms_key.secrets.arn

  recovery_window_in_days = var.recovery_window_days

  tags = merge(local.common_tags, {
    Name      = "${local.secret_prefix}/app"
    SecretFor = "application"
  })
}

resource "aws_secretsmanager_secret_version" "app" {
  secret_id     = aws_secretsmanager_secret.app.id
  secret_string = jsonencode(var.app_secrets)

  lifecycle {
    ignore_changes = [secret_string]
  }
}

################################################################################
# Additional Custom Secrets (arbitrary key/value pairs passed in)
################################################################################

resource "aws_secretsmanager_secret" "custom" {
  for_each = var.custom_secrets

  name        = "${local.secret_prefix}/${each.key}"
  description = each.value.description
  kms_key_id  = aws_kms_key.secrets.arn

  recovery_window_in_days = var.recovery_window_days

  tags = merge(local.common_tags, {
    Name      = "${local.secret_prefix}/${each.key}"
    SecretFor = each.key
  })
}

resource "aws_secretsmanager_secret_version" "custom" {
  for_each = var.custom_secrets

  secret_id     = aws_secretsmanager_secret.custom[each.key].id
  secret_string = each.value.value

  lifecycle {
    ignore_changes = [secret_string]
  }
}

################################################################################
# Resource Policy — restrict access to specific IAM roles
################################################################################

resource "aws_secretsmanager_secret_policy" "db" {
  count      = length(var.allowed_role_arns) > 0 ? 1 : 0
  secret_arn = aws_secretsmanager_secret.db.arn

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "AllowApplicationRoles"
        Effect = "Allow"
        Principal = {
          AWS = var.allowed_role_arns
        }
        Action = [
          "secretsmanager:GetSecretValue",
          "secretsmanager:DescribeSecret"
        ]
        Resource = "*"
      }
    ]
  })
}

resource "aws_secretsmanager_secret_policy" "app" {
  count      = length(var.allowed_role_arns) > 0 ? 1 : 0
  secret_arn = aws_secretsmanager_secret.app.arn

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "AllowApplicationRoles"
        Effect = "Allow"
        Principal = {
          AWS = var.allowed_role_arns
        }
        Action = [
          "secretsmanager:GetSecretValue",
          "secretsmanager:DescribeSecret"
        ]
        Resource = "*"
      }
    ]
  })
}
