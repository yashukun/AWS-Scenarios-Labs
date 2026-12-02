# Phase 3: S3 Vectors as the vector store. Pay per GB and per query, no cluster.
# (OpenSearch Serverless would bill ~$170+/month even when idle.)

resource "aws_s3vectors_vector_bucket" "this" {
  vector_bucket_name = local.vector_bucket_name
  force_destroy      = var.force_destroy

  encryption_configuration = [{
    sse_type    = "AES256"
    kms_key_arn = null
  }]
}

resource "aws_s3vectors_index" "this" {
  vector_bucket_name = aws_s3vectors_vector_bucket.this.vector_bucket_name
  index_name         = var.vector_index_name

  data_type       = "float32"
  dimension       = var.embedding_dimensions # must equal the embeddings model's output size
  distance_metric = "cosine"                 # standard for text similarity

  # Bedrock stores each chunk's text and metadata in these two keys. As *filterable*
  # keys they hit the 2 KB filterable-metadata limit and the sync fails (Phase 3 fallback).
  metadata_configuration {
    non_filterable_metadata_keys = ["AMAZON_BEDROCK_TEXT", "AMAZON_BEDROCK_METADATA"]
  }
}
