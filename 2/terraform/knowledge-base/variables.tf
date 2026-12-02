variable "region" {
  description = "Home region of the lab."
  type        = string
  default     = "us-east-1"
}

variable "name_prefix" {
  description = "Prefix for every resource name and value of the Project tag. Must match the other stacks."
  type        = string
  default     = "acme-genai"
}

variable "owner" {
  description = "Owner tag value."
  type        = string
}

variable "knowledge_base_name" {
  description = "Knowledge Base name (the console guide uses acme-hr-kb)."
  type        = string
  default     = "acme-hr-kb"
}

variable "docs_path" {
  description = "Local folder whose files are uploaded to the docs bucket. Defaults to the lab's fictional HR policies."
  type        = string
  default     = null
}

variable "docs_pattern" {
  description = "Which files in docs_path to upload (fileset pattern)."
  type        = string
  default     = "**/*.md"
}

variable "embedding_model_id" {
  description = "Embeddings model. Changing it means rebuilding the index: vectors from different models aren't comparable."
  type        = string
  default     = "amazon.titan-embed-text-v2:0"
}

variable "embedding_dimensions" {
  description = "Embedding size. Must equal the index dimension (Titan Text Embeddings V2: 256, 512 or 1024)."
  type        = number
  default     = 1024

  validation {
    condition     = contains([256, 512, 1024], var.embedding_dimensions)
    error_message = "Titan Text Embeddings V2 supports 256, 512 or 1024 dimensions."
  }
}

variable "vector_index_name" {
  description = "S3 Vectors index name."
  type        = string
  default     = "hr-policies"
}

variable "auto_sync" {
  description = <<-EOT
    true = run the ingestion job (the console's Sync button) after apply whenever a document
    or the data source changes, and wait for it. Needs the AWS CLI with the same credentials
    as Terraform. false = sync yourself (README shows the command).
  EOT
  type        = bool
  default     = true
}

variable "force_destroy" {
  description = "Let `terraform destroy` delete the docs bucket and vector bucket even when they hold data. Fine for a lab: the docs come from git and the vectors are rebuilt by a sync."
  type        = bool
  default     = true
}
