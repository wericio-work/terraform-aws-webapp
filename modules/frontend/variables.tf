variable "project_name" {
  description = "Project name prefix"
  type        = string
}

variable "environment" {
  description = "Deployment environment"
  type        = string
}

variable "aws_account_id" {
  description = "AWS account ID (used for globally unique S3 bucket name)"
  type        = string
}

variable "domain_name" {
  description = "Custom domain for CloudFront (e.g. app.example.com). Leave empty to use CloudFront default domain."
  type        = string
  default     = ""
}

variable "acm_certificate_arn" {
  description = "ACM certificate ARN (must be in us-east-1 for CloudFront)"
  type        = string
}

variable "api_origin_domain" {
  description = "App Runner domain to proxy /api/* requests to (without https://). Leave empty to disable."
  type        = string
  default     = ""
}

variable "waf_web_acl_arn" {
  description = "ARN of an existing WAF Web ACL to associate with CloudFront (leave empty to skip)"
  type        = string
  default     = null
}

variable "cloudfront_price_class" {
  description = "CloudFront price class (PriceClass_All|PriceClass_200|PriceClass_100)"
  type        = string
  default     = "PriceClass_100"

  validation {
    condition     = contains(["PriceClass_All", "PriceClass_200", "PriceClass_100"], var.cloudfront_price_class)
    error_message = "cloudfront_price_class must be PriceClass_All, PriceClass_200, or PriceClass_100."
  }
}

variable "content_security_policy" {
  description = "Content-Security-Policy header value"
  type        = string
  default     = "default-src 'self'; script-src 'self' 'unsafe-inline'; style-src 'self' 'unsafe-inline'; img-src 'self' data: https:; font-src 'self' data:; connect-src 'self' https:; frame-ancestors 'none';"
}

variable "geo_restriction_type" {
  description = "Type of geo restriction (none|whitelist|blacklist)"
  type        = string
  default     = "none"
}

variable "geo_restriction_locations" {
  description = "List of country codes for geo restriction"
  type        = list(string)
  default     = []
}

variable "access_log_retention_days" {
  description = "Number of days to retain CloudFront access logs"
  type        = number
  default     = 30
}
