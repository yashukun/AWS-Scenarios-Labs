data "aws_caller_identity" "current" {}

locals {
  account_id = data.aws_caller_identity.current.account_id

  docs_bucket_name   = "${var.name_prefix}-docs-${local.account_id}"
  vector_bucket_name = "${var.name_prefix}-vectors-${local.account_id}"

  embedding_model_arn = "arn:aws:bedrock:${var.region}::foundation-model/${var.embedding_model_id}"

  docs_path  = coalesce(var.docs_path, "${path.module}/../../sample-docs")
  docs_files = fileset(local.docs_path, var.docs_pattern)
}
