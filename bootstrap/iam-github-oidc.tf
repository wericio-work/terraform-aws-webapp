################################################################################
# GitHub Actions OIDC — IAM Provider + Deployment Roles
#
# Creates:
#   - OIDC identity provider for token.actions.githubusercontent.com
#   - One IAM role per environment (dev, staging, prod), each with least-privilege
#     permissions scoped to App Runner, ECR, and supporting services.
#
# This runs in the BOOTSTRAP phase (once per account), not per-environment.
#
# After applying, copy the role ARNs into GitHub:
#   Settings → Environments → <env> → Secrets → AWS_ROLE_ARN
################################################################################

################################################################################
# Variables
################################################################################

variable "github_org" {
  description = "GitHub organization or username that owns the repository"
  type        = string
}

variable "github_repo" {
  description = "GitHub repository name (without org prefix)"
  type        = string
}

variable "ecr_repository_arn" {
  description = "ARN of the ECR repository (used in deploy role policies)"
  type        = string
}

variable "app_runner_service_arns" {
  description = "Map of environment name => App Runner service ARN"
  type        = map(string)
  default     = {}
}

variable "secrets_manager_arns" {
  description = "Map of environment name => list of Secrets Manager ARNs"
  type        = map(list(string))
  default     = {}
}

################################################################################
# GitHub OIDC Provider
# Only one provider per AWS account is needed — skip if it already exists.
################################################################################

resource "aws_iam_openid_connect_provider" "github" {
  url             = "https://token.actions.githubusercontent.com"
  client_id_list  = ["sts.amazonaws.com"]

  # GitHub's OIDC thumbprint — stable, but verify at:
  # https://docs.github.com/en/actions/security-for-github-actions/security-hardening-your-deployments/about-security-hardening-with-openid-connect
  thumbprint_list = [
    "6938fd4d98bab03faadb97b34396831e3780aea1",
    "1c58a3a8518e8759bf075b76b750d4f2df264fcd"
  ]

  tags = {
    ManagedBy = "Terraform"
    Project   = var.project_name
  }

  # If the provider already exists (created manually), import it instead:
  # terraform import aws_iam_openid_connect_provider.github \
  #   arn:aws:iam::ACCOUNT_ID:oidc-provider/token.actions.githubusercontent.com
  lifecycle {
    prevent_destroy = true
  }
}

################################################################################
# Local helpers
################################################################################

locals {
  oidc_provider_arn = aws_iam_openid_connect_provider.github.arn
  github_subject_prefix = "repo:${var.github_org}/${var.github_repo}"
}

################################################################################
# IAM Role — Dev
# Trusted by: pushes to `develop` branch only
################################################################################

resource "aws_iam_role" "github_actions_dev" {
  name        = "${var.project_name}-github-actions-dev"
  description = "GitHub Actions OIDC role for ${var.project_name} dev deployments"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid    = "GitHubActionsOIDC"
      Effect = "Allow"
      Principal = {
        Federated = local.oidc_provider_arn
      }
      Action = "sts:AssumeRoleWithWebIdentity"
      Condition = {
        StringEquals = {
          "token.actions.githubusercontent.com:aud" = "sts.amazonaws.com"
        }
        StringLike = {
          # Allow workflows triggered from any branch/PR (CI needs ECR push from PRs too)
          # Tighten to `refs/heads/develop` if you want branch-restricted deploys
          "token.actions.githubusercontent.com:sub" = "${local.github_subject_prefix}:*"
        }
      }
    }]
  })

  max_session_duration = 3600

  tags = {
    ManagedBy   = "Terraform"
    Project     = var.project_name
    Environment = "dev"
    Purpose     = "GitHubActionsOIDC"
  }
}

resource "aws_iam_role_policy" "github_actions_dev" {
  name = "github-actions-dev-policy"
  role = aws_iam_role.github_actions_dev.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      # --- ECR ---
      {
        Sid    = "ECRAuthentication"
        Effect = "Allow"
        Action = ["ecr:GetAuthorizationToken"]
        Resource = "*"
      },
      {
        Sid    = "ECRImageOperations"
        Effect = "Allow"
        Action = [
          "ecr:BatchCheckLayerAvailability",
          "ecr:GetDownloadUrlForLayer",
          "ecr:BatchGetImage",
          "ecr:PutImage",
          "ecr:InitiateLayerUpload",
          "ecr:UploadLayerPart",
          "ecr:CompleteLayerUpload",
          "ecr:DescribeImages",
          "ecr:ListImages"
        ]
        Resource = var.ecr_repository_arn
      },
      # --- App Runner ---
      {
        Sid    = "AppRunnerDeploy"
        Effect = "Allow"
        Action = [
          "apprunner:UpdateService",
          "apprunner:StartDeployment",
          "apprunner:DescribeService",
          "apprunner:ListOperations",
          "apprunner:DescribeOperation"
        ]
        Resource = lookup(var.app_runner_service_arns, "dev", "*")
      },
      # --- IAM PassRole (App Runner needs to assume the instance role) ---
      {
        Sid    = "IAMPassRole"
        Effect = "Allow"
        Action = "iam:PassRole"
        Resource = "arn:aws:iam::${var.aws_account_id}:role/${var.project_name}-dev-*"
        Condition = {
          StringEquals = {
            "iam:PassedToService" = "tasks.apprunner.amazonaws.com"
          }
        }
      }
    ]
  })
}

################################################################################
# IAM Role — Staging
# Trusted by: pushes to `main` branch only
################################################################################

resource "aws_iam_role" "github_actions_staging" {
  name        = "${var.project_name}-github-actions-staging"
  description = "GitHub Actions OIDC role for ${var.project_name} staging deployments"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid    = "GitHubActionsOIDC"
      Effect = "Allow"
      Principal = {
        Federated = local.oidc_provider_arn
      }
      Action = "sts:AssumeRoleWithWebIdentity"
      Condition = {
        StringEquals = {
          "token.actions.githubusercontent.com:aud" = "sts.amazonaws.com"
        }
        StringLike = {
          # Restrict to pushes to main and workflow_dispatch from main
          "token.actions.githubusercontent.com:sub" = [
            "${local.github_subject_prefix}:ref:refs/heads/main:*",
            "${local.github_subject_prefix}:environment:staging"
          ]
        }
      }
    }]
  })

  max_session_duration = 3600

  tags = {
    ManagedBy   = "Terraform"
    Project     = var.project_name
    Environment = "staging"
    Purpose     = "GitHubActionsOIDC"
  }
}

resource "aws_iam_role_policy" "github_actions_staging" {
  name = "github-actions-staging-policy"
  role = aws_iam_role.github_actions_staging.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "ECRAuthentication"
        Effect = "Allow"
        Action = ["ecr:GetAuthorizationToken"]
        Resource = "*"
      },
      {
        Sid    = "ECRImageOperations"
        Effect = "Allow"
        Action = [
          "ecr:BatchCheckLayerAvailability",
          "ecr:GetDownloadUrlForLayer",
          "ecr:BatchGetImage",
          "ecr:PutImage",
          "ecr:InitiateLayerUpload",
          "ecr:UploadLayerPart",
          "ecr:CompleteLayerUpload",
          "ecr:DescribeImages",
          "ecr:ListImages"
        ]
        Resource = var.ecr_repository_arn
      },
      {
        Sid    = "AppRunnerDeploy"
        Effect = "Allow"
        Action = [
          "apprunner:UpdateService",
          "apprunner:StartDeployment",
          "apprunner:DescribeService",
          "apprunner:ListOperations",
          "apprunner:DescribeOperation"
        ]
        Resource = lookup(var.app_runner_service_arns, "staging", "*")
      },
      {
        Sid    = "IAMPassRole"
        Effect = "Allow"
        Action = "iam:PassRole"
        Resource = "arn:aws:iam::${var.aws_account_id}:role/${var.project_name}-staging-*"
        Condition = {
          StringEquals = {
            "iam:PassedToService" = "tasks.apprunner.amazonaws.com"
          }
        }
      }
    ]
  })
}

################################################################################
# IAM Role — Production
# Trusted by: GitHub `production` environment only (enforces the approval gate)
################################################################################

resource "aws_iam_role" "github_actions_prod" {
  name        = "${var.project_name}-github-actions-prod"
  description = "GitHub Actions OIDC role for ${var.project_name} production deployments"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid    = "GitHubActionsOIDC"
      Effect = "Allow"
      Principal = {
        Federated = local.oidc_provider_arn
      }
      Action = "sts:AssumeRoleWithWebIdentity"
      Condition = {
        StringEquals = {
          "token.actions.githubusercontent.com:aud" = "sts.amazonaws.com"
          # CRITICAL: Only the `production` GitHub Environment can assume this role.
          # This means even if someone edits the workflow file, they can't bypass
          # the environment protection rules (required reviewers, wait timer, etc.)
          "token.actions.githubusercontent.com:sub" = "${local.github_subject_prefix}:environment:production"
        }
      }
    }]
  })

  max_session_duration = 3600

  tags = {
    ManagedBy   = "Terraform"
    Project     = var.project_name
    Environment = "prod"
    Purpose     = "GitHubActionsOIDC"
  }
}

resource "aws_iam_role_policy" "github_actions_prod" {
  name = "github-actions-prod-policy"
  role = aws_iam_role.github_actions_prod.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "ECRAuthentication"
        Effect = "Allow"
        Action = ["ecr:GetAuthorizationToken"]
        Resource = "*"
      },
      {
        Sid    = "ECRReadAndRetag"
        Effect = "Allow"
        Action = [
          # Promote (re-tag) existing images only — no upload from CI in prod
          "ecr:BatchCheckLayerAvailability",
          "ecr:GetDownloadUrlForLayer",
          "ecr:BatchGetImage",
          "ecr:PutImage",          # Re-tag
          "ecr:DescribeImages",
          "ecr:ListImages"
        ]
        Resource = var.ecr_repository_arn
      },
      {
        Sid    = "AppRunnerDeploy"
        Effect = "Allow"
        Action = [
          "apprunner:UpdateService",
          "apprunner:StartDeployment",
          "apprunner:DescribeService",
          "apprunner:ListOperations",
          "apprunner:DescribeOperation"
        ]
        Resource = lookup(var.app_runner_service_arns, "prod", "*")
      },
      {
        Sid    = "IAMPassRole"
        Effect = "Allow"
        Action = "iam:PassRole"
        Resource = "arn:aws:iam::${var.aws_account_id}:role/${var.project_name}-prod-*"
        Condition = {
          StringEquals = {
            "iam:PassedToService" = "tasks.apprunner.amazonaws.com"
          }
        }
      }
    ]
  })
}

################################################################################
# Outputs — copy these into GitHub Secrets
################################################################################

output "github_actions_role_arn_dev" {
  description = "IAM role ARN for dev — set as GitHub Environment secret AWS_ROLE_ARN in `dev`"
  value       = aws_iam_role.github_actions_dev.arn
}

output "github_actions_role_arn_staging" {
  description = "IAM role ARN for staging — set as GitHub Environment secret AWS_ROLE_ARN in `staging`"
  value       = aws_iam_role.github_actions_staging.arn
}

output "github_actions_role_arn_prod" {
  description = "IAM role ARN for prod — set as GitHub Environment secret AWS_ROLE_ARN in `production`"
  value       = aws_iam_role.github_actions_prod.arn
}

output "oidc_provider_arn" {
  description = "ARN of the GitHub OIDC provider"
  value       = aws_iam_openid_connect_provider.github.arn
}
