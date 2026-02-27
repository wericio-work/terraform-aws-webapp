output "kms_key_arn" {
  description = "ARN of the KMS key used for secrets encryption"
  value       = aws_kms_key.secrets.arn
}

output "kms_key_id" {
  description = "ID of the KMS key"
  value       = aws_kms_key.secrets.key_id
}

output "db_secret_arn" {
  description = "ARN of the database credentials secret"
  value       = aws_secretsmanager_secret.db.arn
}

output "db_secret_name" {
  description = "Name of the database credentials secret"
  value       = aws_secretsmanager_secret.db.name
}

output "app_secret_arn" {
  description = "ARN of the application secrets"
  value       = aws_secretsmanager_secret.app.arn
}

output "app_secret_name" {
  description = "Name of the application secrets"
  value       = aws_secretsmanager_secret.app.name
}

output "all_secret_arns" {
  description = "List of all secret ARNs managed by this module"
  value = concat(
    [aws_secretsmanager_secret.db.arn, aws_secretsmanager_secret.app.arn],
    [for s in aws_secretsmanager_secret.custom : s.arn]
  )
}

output "custom_secret_arns" {
  description = "Map of custom secret name => ARN"
  value       = { for k, s in aws_secretsmanager_secret.custom : k => s.arn }
}

# Convenience: references suitable for App Runner secret_env_mappings
output "db_secret_env_mappings" {
  description = "Map of env var name => secret ARN:jsonKey for common DB vars"
  value = {
    DB_HOST     = "${aws_secretsmanager_secret.db.arn}:host::"
    DB_PORT     = "${aws_secretsmanager_secret.db.arn}:port::"
    DB_NAME     = "${aws_secretsmanager_secret.db.arn}:dbname::"
    DB_USER     = "${aws_secretsmanager_secret.db.arn}:username::"
    DB_PASSWORD = "${aws_secretsmanager_secret.db.arn}:password::"
    DATABASE_URL = "${aws_secretsmanager_secret.db.arn}:url::"
  }
}
