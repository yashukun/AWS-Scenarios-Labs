variable "region" {
  description = "Home region of the lab. Invocation logging is a per-region setting."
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

variable "landing_zone" {
  description = "true = 🅱️ path: Lab 1's organization trail already records this account, so no trail is created here."
  type        = bool
  default     = false
}

variable "invocation_log_retention_days" {
  description = "CloudWatch retention for /aws/bedrock/invocations. These logs hold everything users type: keep it short."
  type        = number
  default     = 14
}

variable "invocation_log_expiration_days" {
  description = "Days before invocation logs in S3 expire."
  type        = number
  default     = 30
}

variable "cloudtrail_expiration_days" {
  description = "Days before CloudTrail logs in S3 expire (🅰️ path only)."
  type        = number
  default     = 90
}

variable "force_destroy" {
  description = "Let `terraform destroy` delete the log buckets even when they hold logs. false is the safe default for audit data."
  type        = bool
  default     = false
}

# Dashboard: names follow the app stack's naming, so this stack doesn't depend on it
# and can be applied before the first model call.
variable "dashboard_model_id" {
  description = "Model shown on the dashboard's Bedrock widgets."
  type        = string
  default     = "amazon.nova-micro-v1:0"
}

variable "stage_name" {
  description = "API stage shown on the dashboard."
  type        = string
  default     = "prod"
}
