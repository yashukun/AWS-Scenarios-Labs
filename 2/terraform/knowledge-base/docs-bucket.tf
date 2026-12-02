# Phase 3, step 1: the documents bucket (the Knowledge Base's data source).
#
# No aws:SourceVpce deny here on purpose: the Knowledge Base reads this bucket from
# inside Bedrock with its service role, not through our VPC (Phase 3 gotcha).

resource "aws_s3_bucket" "docs" {
  bucket        = local.docs_bucket_name
  force_destroy = var.force_destroy
}

resource "aws_s3_bucket_versioning" "docs" {
  bucket = aws_s3_bucket.docs.id

  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "docs" {
  bucket = aws_s3_bucket.docs.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

resource "aws_s3_bucket_public_access_block" "docs" {
  bucket = aws_s3_bucket.docs.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_ownership_controls" "docs" {
  bucket = aws_s3_bucket.docs.id

  rule {
    object_ownership = "BucketOwnerEnforced"
  }
}

resource "aws_s3_bucket_lifecycle_configuration" "docs" {
  bucket = aws_s3_bucket.docs.id

  rule {
    id     = "expire-old-doc-versions"
    status = "Enabled"

    filter {}

    noncurrent_version_expiration {
      noncurrent_days = 30
    }
  }

  depends_on = [aws_s3_bucket_versioning.docs]
}

# policies/s3/docs-bucket.json (G9)
data "aws_iam_policy_document" "docs_bucket" {
  statement {
    sid     = "G9DenyInsecureTransport"
    effect  = "Deny"
    actions = ["s3:*"]
    resources = [
      aws_s3_bucket.docs.arn,
      "${aws_s3_bucket.docs.arn}/*",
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

resource "aws_s3_bucket_policy" "docs" {
  bucket = aws_s3_bucket.docs.id
  policy = data.aws_iam_policy_document.docs_bucket.json

  depends_on = [aws_s3_bucket_public_access_block.docs]
}

# The four fictional HR policies. Edit a file in sample-docs/ and re-apply:
# its etag changes, Terraform re-uploads it, and the sync below re-runs.
resource "aws_s3_object" "docs" {
  for_each = local.docs_files

  bucket       = aws_s3_bucket.docs.id
  key          = each.value
  source       = "${local.docs_path}/${each.value}"
  etag         = filemd5("${local.docs_path}/${each.value}")
  content_type = endswith(each.value, ".md") ? "text/markdown" : null

  depends_on = [aws_s3_bucket_policy.docs]
}
