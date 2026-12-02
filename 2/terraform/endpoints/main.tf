# Phase 2: private doors to Bedrock and API Gateway.
#
# This is the only stack that bills by the hour (~$0.72/day for 3 endpoints in 1 AZ).
# It's kept on its own so "pause for the day" is `terraform destroy` here and nothing else.
# Recreated endpoints get new vpce- IDs: re-apply the app stack afterwards (README: Pause and resume).

locals {
  interface_endpoints = {
    bedrock-runtime = {
      service = "bedrock-runtime" # Converse / InvokeModel / ApplyGuardrail
      policy  = data.aws_iam_policy_document.bedrock_runtime.json
    }
    bedrock-agent-runtime = {
      service = "bedrock-agent-runtime" # Knowledge Base Retrieve / RetrieveAndGenerate
      policy  = data.aws_iam_policy_document.bedrock_agent_runtime.json
    }
    execute-api = {
      service = "execute-api" # the private REST API
      policy  = var.restrict_execute_api_to_account ? data.aws_iam_policy_document.execute_api.json : null
    }
  }
}

resource "aws_vpc_endpoint" "interface" {
  for_each = local.interface_endpoints

  vpc_id            = local.network.vpc_id
  service_name      = "com.amazonaws.${var.region}.${each.value.service}"
  vpc_endpoint_type = "Interface"
  ip_address_type   = "ipv4"

  subnet_ids         = local.endpoint_subnet_ids
  security_group_ids = [local.network.endpoints_security_group_id]

  # The public hostname (e.g. bedrock-runtime.us-east-1.amazonaws.com) resolves to the
  # endpoint's private IP inside this VPC, so the SDK needs no endpoint_url.
  # For execute-api this also means public APIs are unreachable from this VPC (fine: no internet anyway).
  private_dns_enabled = true

  policy = each.value.policy

  tags = {
    Name = "${var.name_prefix}-${each.key}"
  }
}
