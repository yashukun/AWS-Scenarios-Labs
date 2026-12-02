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

variable "state_bucket" {
  description = "Remote-state bucket from bootstrap. Used to read the network, endpoints and knowledge-base outputs."
  type        = string
}

# ---------------------------------------------------------------------------
# Model and guardrail (Phase 4)
# ---------------------------------------------------------------------------

variable "model_id" {
  description = "Model that writes the answers. Must also be in the endpoints stack's approved_model_ids (G4), or the endpoint policy blocks it."
  type        = string
  default     = "amazon.nova-micro-v1:0"

  validation {
    condition     = !can(regex("^(us|eu|apac|global)\\.", var.model_id))
    error_message = "Use an in-region model ID (amazon.nova-micro-v1:0), not a cross-region inference profile (Phase 0, step 6)."
  }
}

variable "guardrail_name" {
  description = "Guardrail name (the console guide uses acme-hr-guardrail)."
  type        = string
  default     = "acme-hr-guardrail"
}

variable "content_filter_strength" {
  description = "Strength of the hate / insults / sexual / violence / misconduct filters on input and output."
  type        = string
  default     = "HIGH"

  validation {
    condition     = contains(["LOW", "MEDIUM", "HIGH"], var.content_filter_strength)
    error_message = "Must be LOW, MEDIUM or HIGH."
  }
}

variable "grounding_threshold" {
  description = "Contextual grounding: block answers less supported by the retrieved chunks than this (0-1). Tune with real questions; too high blocks correct answers."
  type        = number
  default     = 0.75
}

variable "relevance_threshold" {
  description = "Contextual grounding: block answers less relevant to the question than this (0-1)."
  type        = number
  default     = 0.5
}

# ---------------------------------------------------------------------------
# Lambda and API (Phase 5)
# ---------------------------------------------------------------------------

variable "handler_source" {
  description = "Path to the Lambda handler. Defaults to the lab's app/chat/handler.py."
  type        = string
  default     = null
}

variable "lambda_memory_mb" {
  description = "Lambda memory."
  type        = number
  default     = 256
}

variable "lambda_timeout_seconds" {
  description = "Lambda timeout. 30 s covers a cold start in the VPC plus a RetrieveAndGenerate call."
  type        = number
  default     = 30
}

variable "lambda_reserved_concurrency" {
  description = <<-EOT
    Reserved concurrency (G8). null = none. New accounts often have a total limit of 10 and AWS
    keeps 10 unreserved, so any value fails there (Phase 5 gotcha): rely on API throttling instead.
  EOT
  type        = number
  default     = null
}

variable "log_retention_days" {
  description = "Retention of the Lambda's CloudWatch log group."
  type        = number
  default     = 14
}

variable "stage_name" {
  description = "API stage."
  type        = string
  default     = "prod"
}

variable "throttle_rate_limit" {
  description = "Steady-state requests per second for the whole stage (G8)."
  type        = number
  default     = 2
}

variable "throttle_burst_limit" {
  description = "Burst size for the whole stage (G8)."
  type        = number
  default     = 5
}
