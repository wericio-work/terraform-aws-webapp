# terraform-aws-webapp

Production-ready Terraform project for deploying a full-stack web application on AWS.

## Architecture

```
                         ┌─────────────────────────────────────────────────────┐
                         │                   Route53 (DNS)                     │
                         │  example.com  ──►  CloudFront  ──►  S3 (Frontend)  │
                         │  api.example.com ──────────────────► App Runner     │
                         └─────────────────────────────────────────────────────┘
                                                                      │
                         ┌────────────────── VPC ───────────────────┐ │
                         │  ┌─────────────┐   ┌──────────────────┐  │ │
                         │  │ Public      │   │ Private Subnets  │  │ │
                         │  │ Subnets     │   │                  │  │ │
                         │  │             │   │  ┌────────────┐  │  │◄┘
                         │  │  NAT GW(s)  │   │  │ App Runner │  │  │
                         │  │             │   │  │ VPC Conn.  │  │  │
                         │  └─────────────┘   │  └─────┬──────┘  │  │
                         │                    │        │          │  │
                         │                    │  ┌─────▼──────┐  │  │
                         │                    │  │  RDS        │  │  │
                         │                    │  │  PostgreSQL │  │  │
                         │                    │  └────────────┘  │  │
                         │                    └──────────────────┘  │
                         └──────────────────────────────────────────┘
```

### Components

| Component | Service | Purpose |
|-----------|---------|---------|
| Frontend | S3 + CloudFront | Static SPA/SSG hosting with global CDN |
| Backend | AWS App Runner | Containerized API, auto-scaling |
| Database | RDS PostgreSQL | Managed relational database |
| DNS | Route53 | DNS management |
| TLS | ACM | SSL/TLS certificates (auto-renewed) |
| Secrets | Secrets Manager | Encrypted credential storage |
| Networking | VPC | Isolated network with public/private subnets |

### Key Design Decisions

- **App Runner over ECS/EKS** — zero cluster management, auto-scales to zero in dev, scales out under load
- **VPC Connector** — App Runner runs in public AWS infrastructure but connects to your private VPC for RDS access
- **OAC instead of OAI** — CloudFront Origin Access Control is the modern replacement for OAI
- **Single NAT in dev/staging, one-per-AZ in prod** — significant cost saving in non-prod
- **Per-environment state** — each environment has its own `terraform.tfstate` key in the shared S3 bucket
- **KMS encryption everywhere** — RDS, Secrets Manager, and S3 all use customer-managed KMS keys

---

## Repository Structure

```
terraform-aws-webapp/
├── bootstrap/                  # Run once: creates S3 + DynamoDB for remote state
│   ├── main.tf                 # State bucket + DynamoDB lock table
│   ├── iam-github-oidc.tf      # OIDC provider + IAM roles for GitHub Actions
│   ├── variables.tf
│   ├── outputs.tf
│   └── terraform.tfvars.example
│
├── modules/                    # Reusable modules (no provider blocks)
│   ├── vpc/                    # VPC, subnets, NAT, flow logs, VPC endpoints
│   ├── app-runner/             # App Runner service, IAM, VPC connector, alarms
│   ├── rds/                    # RDS PostgreSQL, parameter group, KMS, alarms
│   ├── frontend/               # S3 bucket, CloudFront, OAC, response headers
│   ├── dns/                    # Route53 records, ACM certificates
│   └── secrets/                # Secrets Manager, KMS, resource policies
│
└── environments/
    ├── dev/                    # Development environment
    │   ├── backend.tf          # Remote state config
    │   ├── main.tf             # Module composition + outputs
    │   ├── variables.tf        # Variable declarations
    │   └── terraform.tfvars    # Non-sensitive values (safe to commit)
    ├── staging/
    └── prod/
```

---

## Prerequisites

- [Terraform](https://developer.hashicorp.com/terraform/downloads) >= 1.6.0
- [AWS CLI](https://aws.amazon.com/cli/) configured with appropriate credentials
- An AWS account with permissions to create the resources below
- A Route53 hosted zone for your domain
- An ECR repository with your application image pushed

### Required IAM Permissions

The Terraform role/user needs permissions to manage:
`IAM`, `VPC`, `EC2`, `RDS`, `AppRunner`, `S3`, `CloudFront`, `Route53`, `ACM`, `SecretsManager`, `KMS`, `CloudWatch`, `DynamoDB`, `Logs`

For least-privilege, use the [AWS managed policy reference](https://docs.aws.amazon.com/aws-managed-policy/latest/reference/policy-list.html) or create a custom policy scoped to your account.

---

## First-Time Setup

### Step 1 — Bootstrap remote state

This only needs to be done **once per AWS account**.

```bash
cd bootstrap
cp terraform.tfvars.example terraform.tfvars
# Edit terraform.tfvars with your account ID and project name

terraform init
terraform apply
# Note the state_bucket_name and dynamodb_table_name from the output
```

### Step 2 — Update backend configs

Open each `environments/*/backend.tf` and replace the placeholder values:

```hcl
terraform {
  backend "s3" {
    bucket         = "<state_bucket_name from bootstrap output>"
    key            = "dev/terraform.tfstate"
    region         = "us-east-1"
    dynamodb_table = "<dynamodb_table_name from bootstrap output>"
    encrypt        = true
  }
}
```

### Step 3 — Configure ECR and push your image

```bash
# Create ECR repository
aws ecr create-repository --repository-name myapp --region us-east-1

# Authenticate Docker to ECR
aws ecr get-login-password --region us-east-1 | \
  docker login --username AWS --password-stdin \
  123456789012.dkr.ecr.us-east-1.amazonaws.com

# Build and push
docker build -t myapp .
docker tag myapp:latest 123456789012.dkr.ecr.us-east-1.amazonaws.com/myapp:latest
docker push 123456789012.dkr.ecr.us-east-1.amazonaws.com/myapp:latest
```

---

## Deploying an Environment

```bash
cd environments/dev   # or staging / prod

# Set sensitive values as environment variables (never in tfvars)
export TF_VAR_app_secrets='{"JWT_SECRET":"your-secret","STRIPE_KEY":"sk_test_..."}'

# Initialize (downloads providers and configures backend)
terraform init

# Preview changes
terraform plan

# Apply
terraform apply
```

### First Apply Notes

On first apply, the DNS module creates ACM certificates and waits for DNS validation. This can take 2–5 minutes. The apply will pause until certificates are validated — this is expected.

---

## Deploying the Frontend

After `terraform apply`, deploy your frontend build to S3:

```bash
# Get outputs
BUCKET=$(terraform output -raw s3_frontend_bucket)
DISTRIBUTION_ID=$(terraform output -raw cloudfront_distribution_id)

# Sync build output
aws s3 sync ./dist s3://$BUCKET --delete

# Invalidate CloudFront cache
aws cloudfront create-invalidation \
  --distribution-id $DISTRIBUTION_ID \
  --paths "/*"
```

---

## Environment Differences

| Setting | dev | staging | prod |
|---------|-----|---------|------|
| NAT Gateways | 1 (shared) | 1 (shared) | 1 per AZ |
| RDS Multi-AZ | No | No | Yes |
| RDS Instance | db.t3.micro | db.t3.small | db.r7g.large |
| App Runner min | 1 | 1 | 2 |
| App Runner max | 3 | 5 | 25 |
| RDS backup days | 1 | 7 | 30 |
| Deletion protection | No | Yes | Yes |
| Final snapshot | No | Yes | Yes |
| apply_immediately | Yes | No | No |
| Auto-deploy on push | Yes | Yes | No |
| Performance Insights | No | Yes (7d) | Yes (2yr) |
| Enhanced monitoring | Off | 60s | 15s |

---

## Secrets Management

Sensitive values are never stored in `.tfvars` files. Use environment variables:

```bash
# Database password is auto-generated by Terraform (random_password resource)
# and stored in Secrets Manager — you never need to set it manually.

# Application secrets
export TF_VAR_app_secrets='{
  "JWT_SECRET": "...",
  "STRIPE_SECRET_KEY": "sk_live_...",
  "SENDGRID_API_KEY": "SG...."
}'
```

The app reads secrets at runtime through App Runner's native Secrets Manager integration — values are injected as environment variables without appearing in the task definition or logs.

### Rotating the DB password

```bash
# Generate a new password in Secrets Manager
aws secretsmanager rotate-secret \
  --secret-id myapp/prod/database \
  --region us-east-1

# Note: the RDS master password must be updated separately if not using
# the RDS-native Secrets Manager rotation (set up rotation lambda for full automation)
```

---

## CI/CD

The GitHub Actions pipeline for building, testing, and deploying to the infrastructure defined here lives in the companion **[github-actions-cicd](../github-actions-cicd)** repository. It covers:

- OIDC authentication (keyless AWS access)
- Docker build + push to ECR
- Automated deploys to dev/staging, manual approvals for prod
- Emergency rollback workflow

The OIDC IAM roles used by that pipeline are provisioned in `bootstrap/iam-github-oidc.tf` in this repository.

---

## Operational Runbook

### Viewing logs

```bash
# App Runner logs (via CloudWatch)
aws logs tail /aws/apprunner/myapp-prod-backend --follow

# RDS logs
aws rds download-db-log-file-portion \
  --db-instance-identifier myapp-prod-postgres \
  --log-file-name error/postgresql.log \
  --starting-token 0
```

### Connecting to RDS (via AWS Session Manager — no bastion needed)

```bash
# Start a port-forward session to RDS using SSM (requires SSM agent on an EC2)
# Alternatively use RDS Proxy or AWS CloudShell with VPC access
aws ssm start-session \
  --target i-instanceid \
  --document-name AWS-StartPortForwardingSessionToRemoteHost \
  --parameters "host=myapp-prod-postgres.xxxx.us-east-1.rds.amazonaws.com,portNumber=5432,localPortNumber=5433"

psql -h localhost -p 5433 -U myapp_admin -d myapp
```

### Scaling App Runner manually

```bash
# Update the auto-scaling config (or modify terraform.tfvars and re-apply)
aws apprunner update-service \
  --service-arn arn:aws:apprunner:... \
  --auto-scaling-configuration-arn arn:aws:apprunner:...
```

---

## Cost Estimates

Approximate monthly costs (us-east-1, on-demand pricing, Feb 2026):

| Environment | Estimated Monthly Cost |
|-------------|----------------------|
| dev | ~$50–80 |
| staging | ~$100–150 |
| prod | ~$400–800+ |

**Largest cost drivers in prod:** RDS Multi-AZ (db.r7g.large ~$250/mo), NAT Gateways (~$45/mo each × 3 AZs), App Runner instances (pay-per-use).

**Cost optimization tips:**
- Use RDS Reserved Instances for prod (up to 60% savings)
- Use Savings Plans for App Runner
- Enable S3 Intelligent-Tiering for the frontend bucket if assets are large
- Use CloudFront PriceClass_100 for non-global audiences

---

## Security Considerations

- All data encrypted at rest (RDS with KMS CMK, S3 with SSE-S3, Secrets Manager with KMS CMK)
- All data encrypted in transit (TLS 1.2+ enforced everywhere, `rds.force_ssl = 1`)
- S3 bucket is private — only accessible via CloudFront OAC
- App Runner VPC connector allows outbound-only traffic from App Runner to your VPC
- Secrets never appear in Terraform state (sensitive = true, lifecycle ignore_changes)
- VPC Flow Logs enabled for all environments
- CloudFront security headers policy applied (HSTS, CSP, X-Frame-Options, etc.)
- No hardcoded credentials anywhere in the codebase

---

## Customization

### Adding a new secret

In the environment `main.tf`, pass additional keys to the secrets module:

```hcl
module "secrets" {
  ...
  app_secrets = merge(var.app_secrets, {
    NEW_API_KEY = "..."  # Or use TF_VAR_app_secrets env var
  })
  custom_secrets = {
    "third-party" = {
      description = "Third-party service credentials"
      value       = jsonencode({ api_key = "...", webhook_secret = "..." })
    }
  }
}
```

### Adding a new environment variable to the app

```hcl
module "app_runner" {
  ...
  environment_variables = merge(var.app_env_vars, {
    ENVIRONMENT  = var.environment
    FEATURE_FLAG = "true"
  })
}
```

### Enabling WAF on CloudFront

```hcl
# Create a WAF WebACL first (must be in us-east-1 for CloudFront)
module "frontend" {
  ...
  waf_web_acl_arn = "arn:aws:wafv2:us-east-1:123456789012:global/webacl/..."
}
```
