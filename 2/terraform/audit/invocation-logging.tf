# Phase 6: Bedrock model invocation logging (control G6). The full prompt and response
# of every model call in this account and region, to S3 and CloudWatch Logs.
#
# The lesson in code: S3 accepts Bedrock's writes because the *bucket policy* says so
# (resource policy); CloudWatch Logs accepts them because Bedrock *assumes a role*
# (identity policy). Same goal, the two halves of IAM.

# ---------------------------------------------------------------------------
# S3 destination
# ---------------------------------------------------------------------------

resource "aws_s3_bucket" "invocation_logs" {
  bucket        = local.invocation_log_bucket_name
  force_destroy = var.force_destroy
}

resource "aws_s3_bucket_versioning" "invocation_logs" {
  bucket = aws_s3_bucket.invocation_logs.id

  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "invocation_logs" {
  bucket = aws_s3_bucket.invocation_logs.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

resource "aws_s3_bucket_public_access_block" "invocation_logs" {
  bucket = aws_s3_bucket.invocation_logs.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_ownership_controls" "invocation_logs" {
  bucket = aws_s3_bucket.invocation_logs.id

  rule {
    object_ownership = "BucketOwnerEnforced"
  }
}

# Invocation logs contain everything users type, including personal data: short retention.
resource "aws_s3_bucket_lifecycle_configuration" "invocation_logs" {
  bucket = aws_s3_bucket.invocation_logs.id

  rule {
    id     = "expire-invocation-logs"
    status = "Enabled"

    filter {}

    expiration {
      days = var.invocation_log_expiration_days
    }

    noncurrent_version_expiration {
      noncurrent_days = 1
    }
  }

  depends_on = [aws_s3_bucket_versioning.invocation_logs]
}

# policies/logging/invocation-log-bucket.json
data "aws_iam_policy_document" "invocation_logs_bucket" {
  statement {
    sid       = "AllowBedrockInvocationLogs"
    actions   = ["s3:PutObject"]
    resources = ["${aws_s3_bucket.invocation_logs.arn}/AWSLogs/${local.account_id}/BedrockModelInvocationLogs/*"]

    principals {
      type        = "Service"
      identifiers = ["bedrock.amazonaws.com"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:SourceAccount"
      values   = [local.account_id]
    }

    condition {
      test     = "ArnLike"
      variable = "aws:SourceArn"
      values   = ["arn:aws:bedrock:${var.region}:${local.account_id}:*"]
    }
  }

  statement {
    sid     = "G9DenyInsecureTransport"
    effect  = "Deny"
    actions = ["s3:*"]
    resources = [
      aws_s3_bucket.invocation_logs.arn,
      "${aws_s3_bucket.invocation_logs.arn}/*",
    ]

    principals {
      type        = "*"
      identifiers = ["*"]
    }

    condition {
      test     = "Bool"
      variable = "aws:SecureTransport"
      values   = ["false"]
    }
  }
}

resource "aws_s3_bucket_policy" "invocation_logs" {
  bucket = aws_s3_bucket.invocation_logs.id
  policy = data.aws_iam_policy_document.invocation_logs_bucket.json

  depends_on = [aws_s3_bucket_public_access_block.invocation_logs]
}

# ---------------------------------------------------------------------------
# CloudWatch Logs destination
# ---------------------------------------------------------------------------

# Bedrock does not create this for you: "The specified log group does not exist."
resource "aws_cloudwatch_log_group" "invocations" {
  name              = local.invocation_log_group_name
  retention_in_days = var.invocation_log_retention_days
}

data "aws_iam_policy_document" "logging_trust" {
  statement {
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["bedrock.amazonaws.com"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:SourceAccount"
      values   = [local.account_id]
    }

    condition {
      test     = "ArnLike"
      variable = "aws:SourceArn"
      values   = ["arn:aws:bedrock:${var.region}:${local.account_id}:*"]
    }
  }
}

resource "aws_iam_role" "bedrock_logging" {
  name               = "${var.name_prefix}-bedrock-logging-role"
  description        = "Bedrock writes model invocation logs to ${local.invocation_log_group_name}"
  assume_role_policy = data.aws_iam_policy_document.logging_trust.json
}

data "aws_iam_policy_document" "bedrock_logging" {
  statement {
    sid       = "WriteInvocationLogs"
    actions   = ["logs:CreateLogStream", "logs:PutLogEvents"]
    resources = ["${aws_cloudwatch_log_group.invocations.arn}:log-stream:*"]
  }
}

resource "aws_iam_role_policy" "bedrock_logging" {
  name   = "${var.name_prefix}-bedrock-logging"
  role   = aws_iam_role.bedrock_logging.id
  policy = data.aws_iam_policy_document.bedrock_logging.json
}

# "Failed to validate permissions for log group ... with role ...": a brand-new role
# isn't usable for a few seconds (Phase 6 field note). Wait instead of retrying by hand.
resource "time_sleep" "logging_role_propagation" {
  create_duration = "30s"

  triggers = {
    role_policy = aws_iam_role_policy.bedrock_logging.policy
  }
}

# ---------------------------------------------------------------------------
# The account + region setting itself
# ---------------------------------------------------------------------------

resource "aws_bedrock_model_invocation_logging_configuration" "this" {
  logging_config {
    text_data_delivery_enabled      = true # chat text only
    image_data_delivery_enabled     = false
    embedding_data_delivery_enabled = false
    video_data_delivery_enabled     = false

    s3_config {
      bucket_name = aws_s3_bucket.invocation_logs.id
    }

    cloudwatch_config {
      log_group_name = aws_cloudwatch_log_group.invocations.name
      role_arn       = aws_iam_role.bedrock_logging.arn
      # No large_data_delivery_s3_config: only needed for payloads > 100 KB or binary data.
    }
  }

  depends_on = [
    aws_s3_bucket_policy.invocation_logs,
    time_sleep.logging_role_propagation,
  ]
}
