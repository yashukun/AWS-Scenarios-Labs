terraform {
  required_version = ">= 1.10.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.71"
    }
  }

  # Local state on purpose: this stack creates the remote state bucket every other stack uses.
  # Keep the terraform.tfstate file it writes (it is gitignored).
}
