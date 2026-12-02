# Phase 5, step 2: the Lambda's role (controls G3, G7).
# Statement IDs match ../../policies/iam/lambda-chat-role.json; here every placeholder
# is filled from the other stacks, so recreated endpoints are picked up on the next apply.

data "aws_iam_policy_document" "lambda_trust" {
  statement {
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["lambda.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "chat" {
  name               = "${var.name_prefix}-chat-role"
  description        = "Lambda ${local.function_name}: query the KB through our VPC endpoints, write chat history"
  assume_role_policy = data.aws_iam_policy_document.lambda_trust.json
}

# Create/delete its network cards in our subnets, and write its own logs.
resource "aws_iam_role_policy_attachment" "vpc_access" {
  role       = aws_iam_role.chat.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSLambdaVPCAccessExecutionRole"
}

data "aws_iam_policy_document" "chat" {
  statement {
    sid       = "KnowledgeBaseRetrieve"
    actions   = ["bedrock:Retrieve"]
    resources = [local.kb.knowledge_base_arn]
  }

  # RetrieveAndGenerate has no resource-level permissions.
  statement {
    sid       = "KnowledgeBaseRetrieveAndGenerate"
    actions   = ["bedrock:RetrieveAndGenerate"]
    resources = ["*"]
  }

  # The KB calls the model on our behalf, with our permissions.
  statement {
    sid       = "InvokeApprovedModel"
    actions   = ["bedrock:InvokeModel"]
    resources = [local.model_arn]
  }

  statement {
    sid       = "ApplyGuardrail"
    actions   = ["bedrock:ApplyGuardrail"]
    resources = [aws_bedrock_guardrail.this.guardrail_arn]
  }

  statement {
    sid       = "ChatHistory"
    actions   = ["dynamodb:PutItem", "dynamodb:Query"]
    resources = [aws_dynamodb_table.chat_history.arn]
  }

  # G3: Bedrock only through our endpoints. Stolen credentials used from a laptop are denied.
  # aws:ViaAWSService = false limits the deny to calls the Lambda makes itself: the KB's
  # own call to the model (on our behalf) doesn't travel through our endpoint.
  statement {
    sid    = "G3DenyBedrockOutsideEndpoint"
    effect = "Deny"
    actions = [
      "bedrock:Retrieve",
      "bedrock:RetrieveAndGenerate",
      "bedrock:InvokeModel",
      "bedrock:InvokeModelWithResponseStream",
      "bedrock:ApplyGuardrail",
    ]
    resources = ["*"]

    condition {
      test     = "StringNotEquals"
      variable = "aws:SourceVpce"
      values   = [local.vpce["bedrock-agent-runtime"], local.vpce["bedrock-runtime"]]
    }

    condition {
      test     = "Bool"
      variable = "aws:ViaAWSService"
      values   = ["false"]
    }
  }
}

resource "aws_iam_role_policy" "chat" {
  name   = "${var.name_prefix}-chat-inline"
  role   = aws_iam_role.chat.id
  policy = data.aws_iam_policy_document.chat.json
}
