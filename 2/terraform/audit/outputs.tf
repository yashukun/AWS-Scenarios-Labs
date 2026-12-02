output "invocation_log_bucket" {
  description = "S3 bucket with full prompts and responses (treat like HR data)."
  value       = aws_s3_bucket.invocation_logs.id
}

output "invocation_log_group" {
  description = "CloudWatch log group with full prompts and responses."
  value       = aws_cloudwatch_log_group.invocations.name
}

output "logging_role_arn" {
  description = "Role Bedrock assumes to write to CloudWatch Logs."
  value       = aws_iam_role.bedrock_logging.arn
}

output "trail_arn" {
  description = "CloudTrail trail (null on the 🅱️ path, where Lab 1's org trail is used)."
  value       = one(aws_cloudtrail.this[*].arn)
}

output "dashboard_url" {
  description = "CloudWatch dashboard."
  value       = "https://${var.region}.console.aws.amazon.com/cloudwatch/home?region=${var.region}#dashboards/dashboard/${aws_cloudwatch_dashboard.this.dashboard_name}"
}
