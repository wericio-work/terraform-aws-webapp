################################################################################
# App Runner Module
# Deploys the backend application using AWS App Runner with auto-scaling,
# health checks, private VPC connectivity, and IAM roles.
################################################################################

locals {
  service_name = "${var.project_name}-${var.environment}-backend"

  common_tags = {
    Environment = var.environment
    Project     = var.project_name
  }
}

################################################################################
# IAM — Instance Role (permissions the app itself has at runtime)
################################################################################

resource "aws_iam_role" "app_runner_instance" {
  name = "${local.service_name}-instance-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Action = "sts:AssumeRole"
      Effect = "Allow"
      Principal = {
        Service = "tasks.apprunner.amazonaws.com"
      }
    }]
  })

  tags = local.common_tags
}

resource "aws_iam_role_policy" "app_runner_instance" {
  name = "app-runner-instance-policy"
  role = aws_iam_role.app_runner_instance.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "SecretsManagerAccess"
        Effect = "Allow"
        Action = [
          "secretsmanager:GetSecretValue",
          "secretsmanager:DescribeSecret"
        ]
        Resource = var.secrets_arns
      },
      {
        Sid    = "S3Access"
        Effect = "Allow"
        Action = [
          "s3:GetObject",
          "s3:PutObject",
          "s3:DeleteObject",
          "s3:ListBucket"
        ]
        Resource = concat(
          [for arn in var.s3_bucket_arns : arn],
          [for arn in var.s3_bucket_arns : "${arn}/*"]
        )
      },
      {
        Sid    = "CloudWatchLogs"
        Effect = "Allow"
        Action = [
          "logs:CreateLogGroup",
          "logs:CreateLogStream",
          "logs:PutLogEvents"
        ]
        Resource = "arn:aws:logs:*:*:*"
      }
    ]
  })
}

################################################################################
# IAM — Access Role (used by App Runner to pull from ECR)
################################################################################

resource "aws_iam_role" "app_runner_access" {
  name = "${local.service_name}-access-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Action = "sts:AssumeRole"
      Effect = "Allow"
      Principal = {
        Service = "build.apprunner.amazonaws.com"
      }
    }]
  })

  tags = local.common_tags
}

resource "aws_iam_role_policy_attachment" "app_runner_access_ecr" {
  role       = aws_iam_role.app_runner_access.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSAppRunnerServicePolicyForECRAccess"
}

################################################################################
# VPC Connector (private connectivity from App Runner to VPC resources)
################################################################################

resource "aws_security_group" "app_runner_connector" {
  name        = "${local.service_name}-vpc-connector"
  description = "Egress rules for App Runner VPC connector"
  vpc_id      = var.vpc_id

  # All egress — App Runner needs to reach RDS, Secrets Manager endpoint, etc.
  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
    description = "Allow all outbound traffic"
  }

  tags = merge(local.common_tags, {
    Name = "${local.service_name}-vpc-connector-sg"
  })
}

resource "aws_apprunner_vpc_connector" "main" {
  vpc_connector_name = "${local.service_name}-connector"
  subnets            = var.private_subnet_ids
  security_groups    = [aws_security_group.app_runner_connector.id]

  tags = local.common_tags
}

################################################################################
# App Runner Service
################################################################################

resource "aws_apprunner_service" "main" {
  service_name = local.service_name

  source_configuration {
    authentication_configuration {
      access_role_arn = aws_iam_role.app_runner_access.arn
    }

    image_repository {
      image_identifier      = var.container_image_uri
      image_repository_type = "ECR"

      image_configuration {
        port = tostring(var.container_port)

        # Pass environment config; secrets are injected via instance role
        runtime_environment_variables = var.environment_variables

        runtime_environment_secrets = {
          for secret_name, secret_arn in var.secret_env_mappings :
          secret_name => secret_arn
        }
      }
    }

    auto_deployments_enabled = var.auto_deploy_enabled
  }

  instance_configuration {
    cpu               = var.cpu
    memory            = var.memory
    instance_role_arn = aws_iam_role.app_runner_instance.arn
  }

  auto_scaling_configuration_arn = aws_apprunner_auto_scaling_configuration_version.main.arn

  health_check_configuration {
    protocol            = "HTTP"
    path                = var.health_check_path
    interval            = 10
    timeout             = 5
    healthy_threshold   = 1
    unhealthy_threshold = 3
  }

  network_configuration {
    egress_configuration {
      egress_type       = "VPC"
      vpc_connector_arn = aws_apprunner_vpc_connector.main.arn
    }

    ingress_configuration {
      is_publicly_accessible = true
    }
  }

  observability_configuration {
    observability_enabled           = true
    observability_configuration_arn = aws_apprunner_observability_configuration.main.arn
  }

  tags = local.common_tags
}

################################################################################
# Auto Scaling Configuration
################################################################################

resource "aws_apprunner_auto_scaling_configuration_version" "main" {
  auto_scaling_configuration_name = "${local.service_name}-autoscaling"

  min_size            = var.min_instances
  max_size            = var.max_instances
  max_concurrency     = var.max_concurrency

  tags = local.common_tags
}

################################################################################
# Observability (X-Ray tracing)
################################################################################

resource "aws_apprunner_observability_configuration" "main" {
  observability_configuration_name = "${local.service_name}-observability"

  trace_configuration {
    vendor = "AWSXRAY"
  }

  tags = local.common_tags
}

################################################################################
# Custom Domain Association (optional — managed by Route53 module)
################################################################################

resource "aws_apprunner_custom_domain_association" "main" {
  count = var.custom_domain != "" ? 1 : 0

  domain_name          = var.custom_domain
  service_arn          = aws_apprunner_service.main.arn
  enable_www_subdomain = false
}

################################################################################
# CloudWatch Alarms
################################################################################

resource "aws_cloudwatch_metric_alarm" "http_5xx_errors" {
  alarm_name          = "${local.service_name}-5xx-errors"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 2
  metric_name         = "Http5xxCount"
  namespace           = "AWS/AppRunner"
  period              = 60
  statistic           = "Sum"
  threshold           = var.alarm_5xx_threshold
  alarm_description   = "App Runner 5xx error rate too high"
  treat_missing_data  = "notBreaching"

  dimensions = {
    ServiceName = aws_apprunner_service.main.service_name
    ServiceID   = aws_apprunner_service.main.service_id
  }

  alarm_actions = var.alarm_sns_topic_arns
  ok_actions    = var.alarm_sns_topic_arns

  tags = local.common_tags
}

resource "aws_cloudwatch_metric_alarm" "request_latency" {
  alarm_name          = "${local.service_name}-high-latency"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 3
  metric_name         = "RequestLatency"
  namespace           = "AWS/AppRunner"
  period              = 60
  extended_statistic  = "p99"
  threshold           = var.alarm_latency_ms_threshold
  alarm_description   = "App Runner p99 latency too high"
  treat_missing_data  = "notBreaching"

  dimensions = {
    ServiceName = aws_apprunner_service.main.service_name
    ServiceID   = aws_apprunner_service.main.service_id
  }

  alarm_actions = var.alarm_sns_topic_arns
  ok_actions    = var.alarm_sns_topic_arns

  tags = local.common_tags
}
