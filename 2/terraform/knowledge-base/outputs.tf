# Read by the app stack (Lambda env var KB_ID, Lambda role).

output "knowledge_base_id" {
  description = "Knowledge Base ID (the <KB_ID> placeholder in the console guide)."
  value       = aws_bedrockagent_knowledge_base.this.id
}

output "knowledge_base_arn" {
  description = "Knowledge Base ARN."
  value       = aws_bedrockagent_knowledge_base.this.arn
}

output "data_source_id" {
  description = "S3 data source ID (needed to start a sync by hand)."
  value       = aws_bedrockagent_data_source.docs.data_source_id
}

output "docs_bucket_name" {
  description = "Documents bucket."
  value       = aws_s3_bucket.docs.id
}

output "vector_index_arn" {
  description = "S3 Vectors index ARN."
  value       = aws_s3vectors_index.this.index_arn
}

output "documents" {
  description = "Objects uploaded to the docs bucket."
  value       = sort(keys(aws_s3_object.docs))
}

output "sync_command" {
  description = "Run this after changing documents outside Terraform."
  value       = "KB_ID=${aws_bedrockagent_knowledge_base.this.id} DS_ID=${aws_bedrockagent_data_source.docs.data_source_id} AWS_REGION=${var.region} ./scripts/sync-kb.sh"
}
