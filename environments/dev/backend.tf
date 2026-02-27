################################################################################
# Remote State Backend — dev
# Replace the bucket/table values with your bootstrap outputs.
################################################################################

terraform {
  backend "s3" {
    bucket         = "myapp-terraform-state-123456789012"
    key            = "dev/terraform.tfstate"
    region         = "us-east-1"
    dynamodb_table = "myapp-terraform-locks"
    encrypt        = true
  }
}
