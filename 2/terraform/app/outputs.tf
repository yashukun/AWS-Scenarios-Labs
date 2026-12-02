output "api_id" {
  description = "API ID (the <API_ID> placeholder in the console guide)."
  value       = aws_api_gateway_rest_api.this.id
}

output "invoke_url" {
  description = "Chat URL. Works only inside the VPC, where execute-api private DNS is on."
  value       = "https://${aws_api_gateway_rest_api.this.id}.execute-api.${var.region}.amazonaws.com/${aws_api_gateway_stage.this.stage_name}/chat"
}

output "invoke_url_vpce" {
  description = "Endpoint-specific URL: for networks connected to the VPC that don't use its private DNS."
  value       = "https://${aws_api_gateway_rest_api.this.id}-${local.vpce["execute-api"]}.execute-api.${var.region}.amazonaws.com/${aws_api_gateway_stage.this.stage_name}/chat"
}

output "function_name" {
  description = "Lambda function."
  value       = aws_lambda_function.chat.function_name
}

output "table_name" {
  description = "Chat-history table."
  value       = aws_dynamodb_table.chat_history.name
}

output "guardrail_id" {
  description = "Guardrail ID (the <GUARDRAIL_ID> placeholder)."
  value       = aws_bedrock_guardrail.this.guardrail_id
}

output "guardrail_version" {
  description = "Guardrail version the Lambda uses."
  value       = aws_bedrock_guardrail_version.this.version
}

output "test_command" {
  description = "Run in the CloudShell VPC environment (Phase 5, step 5)."
  value       = <<-EOT
    eval "$(aws configure export-credentials --format env)"
    curl -s "https://${aws_api_gateway_rest_api.this.id}.execute-api.${var.region}.amazonaws.com/${aws_api_gateway_stage.this.stage_name}/chat" \
      --aws-sigv4 "aws:amz:${var.region}:execute-api" \
      --user "$AWS_ACCESS_KEY_ID:$AWS_SECRET_ACCESS_KEY" \
      -H "x-amz-security-token: $AWS_SESSION_TOKEN" \
      -H 'content-type: application/json' \
      -d '{"question":"How many days of parental leave do I get?"}'
  EOT
}
