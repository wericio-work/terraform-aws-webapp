output "hosted_zone_id" {
  description = "Route53 hosted zone ID"
  value       = data.aws_route53_zone.main.zone_id
}

output "hosted_zone_name_servers" {
  description = "Route53 hosted zone name servers"
  value       = data.aws_route53_zone.main.name_servers
}

output "cloudfront_certificate_arn" {
  description = "ARN of the ACM certificate for CloudFront (us-east-1)"
  value       = aws_acm_certificate_validation.cloudfront.certificate_arn
}

output "regional_certificate_arn" {
  description = "ARN of the regional ACM certificate (for App Runner)"
  value       = var.create_regional_certificate ? aws_acm_certificate_validation.regional[0].certificate_arn : null
}

output "frontend_fqdn" {
  description = "FQDN of the frontend Route53 record"
  value       = var.cloudfront_domain_name != "" ? var.domain_name : null
}

output "api_fqdn" {
  description = "FQDN of the API Route53 record"
  value       = var.api_domain_name != "" ? var.api_domain_name : null
}
