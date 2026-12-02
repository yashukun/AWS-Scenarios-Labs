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
  description = "Remote-state bucket from bootstrap (terraform -chdir=../bootstrap output state_bucket_name). Used to read the network stack's outputs."
  type        = string
}

variable "endpoint_azs" {
  description = <<-EOT
    AZ letters (keys of network's private_subnets) that get an endpoint network card.
    Each AZ costs $0.01/hour per endpoint. One AZ is a lab choice; production uses 2-3.
  EOT
  type        = list(string)
  default     = ["a"]

  validation {
    condition     = length(var.endpoint_azs) >= 1
    error_message = "At least one AZ is needed."
  }
}

variable "approved_model_ids" {
  description = "Foundation models the bedrock-runtime endpoint lets through (control G4). Use in-region on-demand IDs, not us./global. inference profiles (Phase 0, step 6)."
  type        = list(string)
  default = [
    "amazon.nova-micro-v1:0",
    "amazon.nova-lite-v1:0",
  ]
}

variable "restrict_execute_api_to_account" {
  description = <<-EOT
    true = the execute-api endpoint only reaches APIs in this account, so the VPC can't be
    used to call (or send data to) someone else's private API. The console build left this
    endpoint at full access; turning it on changes nothing for the lab's own API.
  EOT
  type        = bool
  default     = true
}
