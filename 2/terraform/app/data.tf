data "aws_caller_identity" "current" {}

# Outputs of the three stacks this one builds on. If endpoints is destroyed (paused),
# this stack can't plan: apply endpoints first, then this stack (README: Pause and resume).
data "terraform_remote_state" "network" {
  backend = "s3"

  config = {
    bucket = var.state_bucket
    key    = "lab-2/network/terraform.tfstate"
    region = var.region
  }
}

data "terraform_remote_state" "endpoints" {
  backend = "s3"

  config = {
    bucket = var.state_bucket
    key    = "lab-2/endpoints/terraform.tfstate"
    region = var.region
  }
}

data "terraform_remote_state" "knowledge_base" {
  backend = "s3"

  config = {
    bucket = var.state_bucket
    key    = "lab-2/knowledge-base/terraform.tfstate"
    region = var.region
  }
}

locals {
  account_id = data.aws_caller_identity.current.account_id

  network = data.terraform_remote_state.network.outputs
  vpce    = data.terraform_remote_state.endpoints.outputs.endpoint_ids
  kb      = data.terraform_remote_state.knowledge_base.outputs

  function_name  = "${var.name_prefix}-chat"
  table_name     = "${var.name_prefix}-chat-history" # network's DynamoDB endpoint policy uses the same name
  model_arn      = "arn:aws:bedrock:${var.region}::foundation-model/${var.model_id}"
  handler_source = coalesce(var.handler_source, "${path.module}/../../app/chat/handler.py")
}
