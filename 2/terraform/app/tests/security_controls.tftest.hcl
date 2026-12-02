# Offline test of controls G2, G3, G5, G8: mocked AWS provider and fake outputs from
# the other stacks, so it needs no credentials and creates nothing.
#
#   cd app && terraform init -backend=false && terraform test

mock_provider "aws" {
  mock_data "aws_caller_identity" {
    defaults = {
      account_id = "111122223333"
    }
  }

  mock_data "aws_iam_policy_document" {
    defaults = {
      json = "{\"Version\":\"2012-10-17\",\"Statement\":[]}"
    }
  }

  # Mocked values must still look like ARNs where the provider validates them.
  mock_resource "aws_bedrock_guardrail" {
    defaults = {
      guardrail_id  = "gr1234567890"
      guardrail_arn = "arn:aws:bedrock:us-east-1:111122223333:guardrail/gr1234567890"
    }
  }

  mock_resource "aws_iam_role" {
    defaults = {
      arn = "arn:aws:iam::111122223333:role/acme-genai-chat-role"
    }
  }

  mock_resource "aws_dynamodb_table" {
    defaults = {
      arn = "arn:aws:dynamodb:us-east-1:111122223333:table/acme-genai-chat-history"
    }
  }

  mock_resource "aws_lambda_function" {
    defaults = {
      arn        = "arn:aws:lambda:us-east-1:111122223333:function:acme-genai-chat"
      invoke_arn = "arn:aws:apigateway:us-east-1:lambda:path/2015-03-31/functions/arn:aws:lambda:us-east-1:111122223333:function:acme-genai-chat/invocations"
    }
  }

  mock_resource "aws_api_gateway_rest_api" {
    defaults = {
      execution_arn = "arn:aws:execute-api:us-east-1:111122223333:abc123"
    }
  }

  mock_resource "aws_bedrock_guardrail_version" {
    defaults = {
      version = "1"
    }
  }
}

override_data {
  target = data.terraform_remote_state.network
  values = {
    outputs = {
      private_subnet_ids       = { a = "subnet-aaaa", b = "subnet-bbbb" }
      lambda_security_group_id = "sg-lambda"
    }
  }
}

override_data {
  target = data.terraform_remote_state.endpoints
  values = {
    outputs = {
      endpoint_ids = {
        bedrock-runtime       = "vpce-runtime"
        bedrock-agent-runtime = "vpce-agent"
        execute-api           = "vpce-api"
      }
    }
  }
}

override_data {
  target = data.terraform_remote_state.knowledge_base
  values = {
    outputs = {
      knowledge_base_id  = "KB12345678"
      knowledge_base_arn = "arn:aws:bedrock:us-east-1:111122223333:knowledge-base/KB12345678"
    }
  }
}

variables {
  owner        = "test"
  state_bucket = "test-bucket"
}

run "g2_api_is_private_and_signed" {
  command = apply

  assert {
    condition     = aws_api_gateway_rest_api.this.endpoint_configuration[0].types == tolist(["PRIVATE"])
    error_message = "The API must be PRIVATE."
  }

  assert {
    condition     = aws_api_gateway_rest_api.this.endpoint_configuration[0].vpc_endpoint_ids == toset(["vpce-api"])
    error_message = "The API must be bound to our execute-api endpoint."
  }

  assert {
    condition     = aws_api_gateway_method.chat_post.authorization == "AWS_IAM"
    error_message = "POST /chat must use IAM (SigV4) auth so every caller is identified."
  }

  assert {
    condition = anytrue([
      for s in data.aws_iam_policy_document.api.statement :
      s.effect == "Deny" && anytrue([for c in s.condition : c.variable == "aws:SourceVpce" && c.test == "StringNotEquals" && contains(c.values, "vpce-api")])
    ])
    error_message = "The resource policy must deny calls that don't come through our execute-api endpoint."
  }
}

run "g3_bedrock_only_via_endpoints" {
  command = apply

  assert {
    condition = anytrue([
      for s in data.aws_iam_policy_document.chat.statement :
      s.sid == "G3DenyBedrockOutsideEndpoint" && s.effect == "Deny" &&
      anytrue([for c in s.condition : c.variable == "aws:SourceVpce" && toset(c.values) == toset(["vpce-runtime", "vpce-agent"])]) &&
      anytrue([for c in s.condition : c.variable == "aws:ViaAWSService" && c.values == tolist(["false"])])
    ])
    error_message = "The Lambda role must deny Bedrock outside our endpoints, exempting calls made by AWS services on our behalf."
  }

  assert {
    condition = alltrue(flatten([
      for s in data.aws_iam_policy_document.chat.statement : [for a in s.actions : !endswith(a, ":*")]
    ]))
    error_message = "G7: no wildcard actions in the Lambda role."
  }
}

run "lambda_runs_in_private_subnets" {
  command = apply

  assert {
    condition     = toset(aws_lambda_function.chat.vpc_config[0].subnet_ids) == toset(["subnet-aaaa", "subnet-bbbb"])
    error_message = "Lambda must run in the private subnets."
  }

  assert {
    condition     = aws_lambda_function.chat.environment[0].variables.GUARDRAIL_VERSION == "1"
    error_message = "Lambda must use a numbered guardrail version, not DRAFT."
  }
}

run "g5_guardrail_policies" {
  command = apply

  assert {
    condition = anytrue([
      for f in aws_bedrock_guardrail.this.content_policy_config[0].filters_config :
      f.type == "PROMPT_ATTACK" && f.input_strength == "HIGH"
    ])
    error_message = "The prompt-attack filter must be HIGH on input."
  }

  assert {
    condition     = length(aws_bedrock_guardrail.this.topic_policy_config[0].topics_config) == 3
    error_message = "Three denied topics expected: legal-advice, others-compensation, investment-advice."
  }

  assert {
    condition     = length(aws_bedrock_guardrail.this.contextual_grounding_policy_config[0].filters_config) == 2
    error_message = "Grounding and relevance checks must both be on."
  }
}

run "g8_throttling" {
  command = apply

  assert {
    condition     = aws_api_gateway_method_settings.all.settings[0].throttling_rate_limit == 2 && aws_api_gateway_method_settings.all.settings[0].throttling_burst_limit == 5
    error_message = "Stage throttling must be 2 req/s, burst 5."
  }
}
