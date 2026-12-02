# Phase 6, step 6: one page to watch the assistant.
# Widgets reference resources by name, so the dashboard can exist before the app does
# (it just shows "no data" until the first call).

locals {
  lambda_log_group = "/aws/lambda/${local.function_name}"

  dashboard_widgets = [
    {
      type   = "metric"
      x      = 0
      y      = 0
      width  = 8
      height = 6
      properties = {
        title  = "Lambda: invocations, errors"
        region = var.region
        stat   = "Sum"
        period = 300
        metrics = [
          ["AWS/Lambda", "Invocations", "FunctionName", local.function_name],
          [".", "Errors", ".", "."],
          [".", "Throttles", ".", "."],
        ]
      }
    },
    {
      type   = "metric"
      x      = 8
      y      = 0
      width  = 8
      height = 6
      properties = {
        title  = "Lambda: duration (ms)"
        region = var.region
        period = 300
        metrics = [
          ["AWS/Lambda", "Duration", "FunctionName", local.function_name, { stat = "Average" }],
          ["...", { stat = "Maximum" }],
        ]
      }
    },
    {
      type   = "metric"
      x      = 16
      y      = 0
      width  = 8
      height = 6
      properties = {
        title  = "API Gateway: requests, 4XX (incl. 429 throttles), 5XX"
        region = var.region
        stat   = "Sum"
        period = 300
        metrics = [
          ["AWS/ApiGateway", "Count", "ApiName", local.api_name, "Stage", var.stage_name],
          [".", "4XXError", ".", ".", ".", "."],
          [".", "5XXError", ".", ".", ".", "."],
        ]
      }
    },
    {
      type   = "metric"
      x      = 0
      y      = 6
      width  = 12
      height = 6
      properties = {
        title  = "Bedrock ${var.dashboard_model_id}: invocations and tokens"
        region = var.region
        stat   = "Sum"
        period = 300
        metrics = [
          ["AWS/Bedrock", "Invocations", "ModelId", var.dashboard_model_id],
          [".", "InputTokenCount", ".", ".", { yAxis = "right" }],
          [".", "OutputTokenCount", ".", ".", { yAxis = "right" }],
        ]
      }
    },
    {
      type   = "log"
      x      = 12
      y      = 6
      width  = 12
      height = 6
      properties = {
        title  = "Guardrail interventions (from the Lambda log)"
        region = var.region
        view   = "timeSeries"
        query  = "SOURCE '${local.lambda_log_group}' | filter @message like /guardrailAction/ | parse @message '\"guardrailAction\": \"*\"' as action | stats count(*) by action, bin(1h)"
      }
    },
  ]
}

resource "aws_cloudwatch_dashboard" "this" {
  dashboard_name = var.name_prefix
  dashboard_body = jsonencode({ widgets = local.dashboard_widgets })
}
