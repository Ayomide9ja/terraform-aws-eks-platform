terraform {
  required_version = ">= 1.6.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
    tls = {
      source  = "hashicorp/tls"
      version = "~> 4.0"
    }
  }

  # Partial backend configuration: supply bucket/key/region at init time,
  # e.g. terraform init -backend-config=backend.hcl
  # See backend.hcl.example. No account-specific values live in this repo.
  backend "s3" {}
}
