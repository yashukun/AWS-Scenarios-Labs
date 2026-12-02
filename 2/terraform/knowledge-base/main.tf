# Phase 3, steps 2-3: the Knowledge Base (managed RAG) and its S3 data source.
#
# Equivalent of the console's "Self-managed KB -> Unstructured Vector Store KB":
# we pick the embeddings model, the chunking and the vector store ourselves.
#
# Remember: the Knowledge Base does NOT run in our VPC. Ingestion and retrieval happen
# inside Bedrock. Our VPC endpoint protects the Lambda's call *to* Bedrock, not
# Bedrock's own access to S3 (that's the service role + bucket policy).

resource "aws_bedrockagent_knowledge_base" "this" {
  name        = var.knowledge_base_name
  description = "AcmeCorp HR policies (Lab 2)"
  role_arn    = aws_iam_role.kb.arn

  knowledge_base_configuration {
    type = "VECTOR"

    vector_knowledge_base_configuration {
      embedding_model_arn = local.embedding_model_arn

      embedding_model_configuration {
        bedrock_embedding_model_configuration {
          dimensions          = var.embedding_dimensions
          embedding_data_type = "FLOAT32"
        }
      }
    }
  }

  storage_configuration {
    type = "S3_VECTORS"

    s3_vectors_configuration {
      index_arn = aws_s3vectors_index.this.index_arn
    }
  }

  depends_on = [time_sleep.kb_role_propagation]
}

resource "aws_bedrockagent_data_source" "docs" {
  knowledge_base_id = aws_bedrockagent_knowledge_base.this.id
  name              = "${var.name_prefix}-docs"
  description       = "s3://${aws_s3_bucket.docs.id}"

  # On destroy, also delete this data source's vectors from the index.
  data_deletion_policy = "DELETE"

  data_source_configuration {
    type = "S3"

    s3_configuration {
      bucket_arn = aws_s3_bucket.docs.arn
    }
  }

  # No vector_ingestion_configuration block = default parser + default chunking
  # (~300 tokens), same as the console guide.
}

# Phase 3, step 3: Sync. The KB doesn't watch the bucket; something has to start an
# ingestion job. This re-runs only when a document or the data source changes.
resource "terraform_data" "sync" {
  count = var.auto_sync ? 1 : 0

  triggers_replace = {
    data_source = aws_bedrockagent_data_source.docs.data_source_id
    docs        = sha256(join(",", [for k in sort(keys(aws_s3_object.docs)) : "${k}=${aws_s3_object.docs[k].etag}"]))
  }

  provisioner "local-exec" {
    command = "${path.module}/scripts/sync-kb.sh"

    environment = {
      KB_ID      = aws_bedrockagent_knowledge_base.this.id
      DS_ID      = aws_bedrockagent_data_source.docs.data_source_id
      AWS_REGION = var.region
    }
  }

  depends_on = [aws_s3_object.docs]
}
