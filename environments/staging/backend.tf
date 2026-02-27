terraform {
  backend "s3" {
    bucket         = "myapp-terraform-state-123456789012"
    key            = "staging/terraform.tfstate"
    region         = "us-east-1"
    dynamodb_table = "myapp-terraform-locks"
    encrypt        = true
  }
}
