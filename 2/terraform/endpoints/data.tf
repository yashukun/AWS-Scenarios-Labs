data "aws_caller_identity" "current" {}

# The network stack's outputs (VPC, subnets, security groups).
data "terraform_remote_state" "network" {
  backend = "s3"

  config = {
    bucket = var.state_bucket
    key    = "lab-2/network/terraform.tfstate"
    region = var.region
  }
}

locals {
  account_id = data.aws_caller_identity.current.account_id
  network    = data.terraform_remote_state.network.outputs

  endpoint_subnet_ids = [for az in var.endpoint_azs : local.network.private_subnet_ids[az]]
}
