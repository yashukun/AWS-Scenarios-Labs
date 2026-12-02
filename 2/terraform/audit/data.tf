data "aws_caller_identity" "current" {}

locals {
  account_id = data.aws_caller_identity.current.account_id

  invocation_log_bucket_name = "${var.name_prefix}-invocation-logs-${local.account_id}"
  invocation_log_group_name  = "/aws/bedrock/invocations" # exactly this: no trailing "/" (Phase 6 field note)

  create_trail      = !var.landing_zone
  trail_name        = "${var.name_prefix}-trail"
  trail_bucket_name = "${var.name_prefix}-cloudtrail-${local.account_id}"
  # Known before the trail exists, so the bucket policy can be scoped to it.
  trail_arn = "arn:aws:cloudtrail:${var.region}:${local.account_id}:trail/${local.trail_name}"

  # Same names the app stack creates.
  function_name = "${var.name_prefix}-chat"
  api_name      = "${var.name_prefix}-api"
}
