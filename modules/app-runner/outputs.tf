output "service_arn" {
  description = "ARN of the App Runner service"
  value       = aws_apprunner_service.main.arn
}

output "service_id" {
  description = "ID of the App Runner service"
  value       = aws_apprunner_service.main.service_id
}

output "service_url" {
  description = "Default URL of the App Runner service (without https://)"
  value       = aws_apprunner_service.main.service_url
}

output "service_https_url" {
  description = "Full HTTPS URL of the App Runner service"
  value       = "https://${aws_apprunner_service.main.service_url}"
}

output "vpc_connector_arn" {
  description = "ARN of the VPC connector"
  value       = aws_apprunner_vpc_connector.main.arn
}

output "security_group_id" {
  description = "Security group ID of the VPC connector"
  value       = aws_security_group.app_runner_connector.id
}

output "instance_role_arn" {
  description = "ARN of the instance IAM role"
  value       = aws_iam_role.app_runner_instance.arn
}

output "custom_domain_validation_records" {
  description = "DNS validation records for the custom domain (if configured)"
  value = var.custom_domain != "" ? [
    for record in aws_apprunner_custom_domain_association.main[0].certificate_validation_records : {
      name  = record.name
      type  = record.type
      value = record.value
    }
  ] : []
}
