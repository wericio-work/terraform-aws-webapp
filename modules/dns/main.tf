################################################################################
# DNS Module — Route53 + ACM
# Manages the hosted zone, ACM certificates with DNS validation, and
# DNS records for CloudFront and App Runner.
#
# NOTE: ACM certificates for CloudFront MUST be created in us-east-1.
#       This module uses a provider alias for that region.
################################################################################

terraform {
  required_providers {
    aws = {
      source                = "hashicorp/aws"
      version               = "~> 5.0"
      configuration_aliases = [aws.us_east_1]
    }
  }
}

locals {
  common_tags = {
    Environment = var.environment
    Project     = var.project_name
  }
}

################################################################################
# Route53 Hosted Zone (data source — zone must already exist or be created once)
################################################################################

data "aws_route53_zone" "main" {
  name         = var.root_domain
  private_zone = false
}

################################################################################
# ACM Certificate — us-east-1 (required for CloudFront)
################################################################################

resource "aws_acm_certificate" "cloudfront" {
  provider = aws.us_east_1

  domain_name               = var.domain_name
  subject_alternative_names = var.subject_alternative_names
  validation_method         = "DNS"

  lifecycle {
    create_before_destroy = true
  }

  tags = merge(local.common_tags, {
    Name = "${var.project_name}-${var.environment}-cloudfront-cert"
  })
}

resource "aws_route53_record" "cloudfront_cert_validation" {
  for_each = {
    for dvo in aws_acm_certificate.cloudfront.domain_validation_options :
    dvo.domain_name => {
      name   = dvo.resource_record_name
      record = dvo.resource_record_value
      type   = dvo.resource_record_type
    }
  }

  zone_id         = data.aws_route53_zone.main.zone_id
  name            = each.value.name
  type            = each.value.type
  records         = [each.value.record]
  ttl             = 60
  allow_overwrite = true
}

resource "aws_acm_certificate_validation" "cloudfront" {
  provider = aws.us_east_1

  certificate_arn         = aws_acm_certificate.cloudfront.arn
  validation_record_fqdns = [for r in aws_route53_record.cloudfront_cert_validation : r.fqdn]
}

################################################################################
# ACM Certificate — regional (for App Runner custom domain, if in same region)
################################################################################

resource "aws_acm_certificate" "regional" {
  count = var.create_regional_certificate ? 1 : 0

  domain_name               = var.api_domain_name != "" ? var.api_domain_name : var.domain_name
  subject_alternative_names = var.api_subject_alternative_names
  validation_method         = "DNS"

  lifecycle {
    create_before_destroy = true
  }

  tags = merge(local.common_tags, {
    Name = "${var.project_name}-${var.environment}-regional-cert"
  })
}

resource "aws_route53_record" "regional_cert_validation" {
  for_each = var.create_regional_certificate ? {
    for dvo in aws_acm_certificate.regional[0].domain_validation_options :
    dvo.domain_name => {
      name   = dvo.resource_record_name
      record = dvo.resource_record_value
      type   = dvo.resource_record_type
    }
  } : {}

  zone_id         = data.aws_route53_zone.main.zone_id
  name            = each.value.name
  type            = each.value.type
  records         = [each.value.record]
  ttl             = 60
  allow_overwrite = true
}

resource "aws_acm_certificate_validation" "regional" {
  count = var.create_regional_certificate ? 1 : 0

  certificate_arn         = aws_acm_certificate.regional[0].arn
  validation_record_fqdns = [for r in aws_route53_record.regional_cert_validation : r.fqdn]
}

################################################################################
# Route53 Record — Frontend (Alias to CloudFront)
################################################################################

resource "aws_route53_record" "frontend" {
  count = var.cloudfront_domain_name != "" ? 1 : 0

  zone_id = data.aws_route53_zone.main.zone_id
  name    = var.domain_name
  type    = "A"

  alias {
    name                   = var.cloudfront_domain_name
    zone_id                = var.cloudfront_hosted_zone_id
    evaluate_target_health = false
  }
}

resource "aws_route53_record" "frontend_ipv6" {
  count = var.cloudfront_domain_name != "" ? 1 : 0

  zone_id = data.aws_route53_zone.main.zone_id
  name    = var.domain_name
  type    = "AAAA"

  alias {
    name                   = var.cloudfront_domain_name
    zone_id                = var.cloudfront_hosted_zone_id
    evaluate_target_health = false
  }
}

################################################################################
# Route53 Record — API / Backend (CNAME to App Runner)
################################################################################

resource "aws_route53_record" "api" {
  count = var.app_runner_domain != "" && var.api_domain_name != "" ? 1 : 0

  zone_id = data.aws_route53_zone.main.zone_id
  name    = var.api_domain_name
  type    = "CNAME"
  ttl     = 300
  records = [var.app_runner_domain]
}

################################################################################
# App Runner Custom Domain Validation Records
################################################################################

resource "aws_route53_record" "app_runner_validation" {
  for_each = {
    for record in var.app_runner_validation_records :
    record.name => record
  }

  zone_id         = data.aws_route53_zone.main.zone_id
  name            = each.value.name
  type            = each.value.type
  records         = [each.value.value]
  ttl             = 300
  allow_overwrite = true
}

################################################################################
# Health Check + Failover (optional, for production resilience)
################################################################################

resource "aws_route53_health_check" "frontend" {
  count = var.enable_health_checks ? 1 : 0

  fqdn              = var.domain_name
  port              = 443
  type              = "HTTPS"
  resource_path     = "/"
  failure_threshold = 3
  request_interval  = 30

  tags = merge(local.common_tags, {
    Name = "${var.project_name}-${var.environment}-frontend-health-check"
  })
}
