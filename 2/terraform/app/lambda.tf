# Phase 5, step 3: the chat function, inside the private subnets.
#
# It has no route to the internet. boto3 reaches Bedrock through the interface endpoints
# (private DNS) and DynamoDB through the gateway endpoint. Its own logs still reach
# CloudWatch, because the Lambda service ships them, not our code.
# (X-Ray tracing is left off for the same reason: the SDK would need an xray endpoint.)

data "archive_file" "chat" {
  type        = "zip"
  source_file = local.handler_source
  output_path = "${path.module}/.build/chat.zip"
}

# Created by Terraform (not by Lambda on first run) so retention is set and destroy removes it.
resource "aws_cloudwatch_log_group" "chat" {
  name              = "/aws/lambda/${local.function_name}"
  retention_in_days = var.log_retention_days
}

resource "aws_lambda_function" "chat" {
  function_name = local.function_name
  description   = "AcmeAssist: RetrieveAndGenerate with guardrail, history in DynamoDB"
  role          = aws_iam_role.chat.arn

  runtime       = "python3.12"
  architectures = ["arm64"]
  handler       = "handler.handler" # file handler.py, function handler() (the console guide uses lambda_function.handler)

  filename         = data.archive_file.chat.output_path
  source_code_hash = data.archive_file.chat.output_base64sha256

  memory_size                    = var.lambda_memory_mb
  timeout                        = var.lambda_timeout_seconds
  reserved_concurrent_executions = coalesce(var.lambda_reserved_concurrency, -1)

  vpc_config {
    subnet_ids         = values(local.network.private_subnet_ids)
    security_group_ids = [local.network.lambda_security_group_id]
  }

  environment {
    variables = {
      KB_ID             = local.kb.knowledge_base_id
      MODEL_ARN         = local.model_arn
      GUARDRAIL_ID      = aws_bedrock_guardrail.this.guardrail_id
      GUARDRAIL_VERSION = aws_bedrock_guardrail_version.this.version
      TABLE_NAME        = aws_dynamodb_table.chat_history.name
    }
  }

  logging_config {
    log_format = "Text"
    log_group  = aws_cloudwatch_log_group.chat.name
  }

  depends_on = [
    aws_iam_role_policy_attachment.vpc_access, # ENI permissions must exist before a VPC function is created
    aws_iam_role_policy.chat,
  ]
}
