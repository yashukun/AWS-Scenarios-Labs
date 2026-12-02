# Phase 5, step 4: the private REST API (controls G2, G8).
# REST, not HTTP API: only REST APIs can be private.

resource "aws_api_gateway_rest_api" "this" {
  name        = "${var.name_prefix}-api"
  description = "AcmeAssist private API: reachable only through the execute-api VPC endpoint"

  endpoint_configuration {
    types            = ["PRIVATE"]
    vpc_endpoint_ids = [local.vpce["execute-api"]]
  }
}

# policies/api/resource-policy.json. Without a resource policy a private API rejects every call.
data "aws_iam_policy_document" "api" {
  statement {
    sid       = "AllowOurAccountPrincipals"
    effect    = "Allow"
    actions   = ["execute-api:Invoke"]
    resources = ["execute-api:/*"]

    principals {
      type        = "AWS"
      identifiers = ["arn:aws:iam::${local.account_id}:root"]
    }
  }

  statement {
    sid       = "G2DenyUnlessViaOurEndpoint"
    effect    = "Deny"
    actions   = ["execute-api:Invoke"]
    resources = ["execute-api:/*"]

    principals {
      type        = "*"
      identifiers = ["*"]
    }

    condition {
      test     = "StringNotEquals"
      variable = "aws:SourceVpce"
      values   = [local.vpce["execute-api"]]
    }
  }
}

resource "aws_api_gateway_rest_api_policy" "this" {
  rest_api_id = aws_api_gateway_rest_api.this.id
  policy      = data.aws_iam_policy_document.api.json
}

resource "aws_api_gateway_resource" "chat" {
  rest_api_id = aws_api_gateway_rest_api.this.id
  parent_id   = aws_api_gateway_rest_api.this.root_resource_id
  path_part   = "chat"
}

# IAM auth: callers sign with SigV4, API Gateway checks execute-api:Invoke and passes
# the caller's ARN to Lambda (requestContext.identity.userArn) for the audit trail.
resource "aws_api_gateway_method" "chat_post" {
  rest_api_id   = aws_api_gateway_rest_api.this.id
  resource_id   = aws_api_gateway_resource.chat.id
  http_method   = "POST"
  authorization = "AWS_IAM"
}

resource "aws_api_gateway_integration" "chat_post" {
  rest_api_id             = aws_api_gateway_rest_api.this.id
  resource_id             = aws_api_gateway_resource.chat.id
  http_method             = aws_api_gateway_method.chat_post.http_method
  type                    = "AWS_PROXY" # Lambda proxy integration
  integration_http_method = "POST"      # always POST for Lambda, whatever the method is
  uri                     = aws_lambda_function.chat.invoke_arn
}

# What the console adds silently when you pick the Lambda: API Gateway may invoke it,
# for this API, method and path only.
resource "aws_lambda_permission" "api" {
  statement_id  = "AllowPrivateApiInvoke"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.chat.function_name
  principal     = "apigateway.amazonaws.com"
  source_arn    = "${aws_api_gateway_rest_api.this.execution_arn}/*/${aws_api_gateway_method.chat_post.http_method}${aws_api_gateway_resource.chat.path}"
}

# "Redeploy after every change" (Phase 5 field note), automated: any change to the
# routes, integration or resource policy produces a new deployment.
resource "aws_api_gateway_deployment" "this" {
  rest_api_id = aws_api_gateway_rest_api.this.id

  triggers = {
    redeployment = sha1(jsonencode([
      aws_api_gateway_resource.chat.id,
      aws_api_gateway_method.chat_post,
      aws_api_gateway_integration.chat_post,
      aws_api_gateway_rest_api_policy.this.policy,
    ]))
  }

  lifecycle {
    create_before_destroy = true
  }

  depends_on = [
    aws_api_gateway_integration.chat_post,
    aws_api_gateway_rest_api_policy.this,
  ]
}

resource "aws_api_gateway_stage" "this" {
  rest_api_id   = aws_api_gateway_rest_api.this.id
  deployment_id = aws_api_gateway_deployment.this.id
  stage_name    = var.stage_name
}

# G8: throttle the whole stage. Beyond this, callers get 429 Too Many Requests.
resource "aws_api_gateway_method_settings" "all" {
  rest_api_id = aws_api_gateway_rest_api.this.id
  stage_name  = aws_api_gateway_stage.this.stage_name
  method_path = "*/*"

  settings {
    metrics_enabled        = true
    throttling_rate_limit  = var.throttle_rate_limit
    throttling_burst_limit = var.throttle_burst_limit
  }
}
