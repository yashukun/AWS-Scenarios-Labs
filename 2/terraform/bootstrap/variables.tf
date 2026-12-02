variable "region" {
  description = "Home region of the lab. Everything in Lab 2 lives here."
  type        = string
  default     = "us-east-1"
}

variable "name_prefix" {
  description = "Prefix for every resource name. Also the value of the Project tag that Phase 8 cleanup filters on."
  type        = string
  default     = "acme-genai"

  validation {
    condition     = can(regex("^[a-z0-9-]{3,20}$", var.name_prefix))
    error_message = "name_prefix must be 3-20 chars of lowercase letters, digits or hyphens."
  }
}

variable "owner" {
  description = "Owner tag value (team or person responsible)."
  type        = string
}

variable "landing_zone" {
  description = "true = 🅱️ path (deployed into a Lab 1 workload account). The Lab 1 budget already covers the account, so no budget is created here."
  type        = bool
  default     = false
}

variable "budget_limit_usd" {
  description = "Monthly cost budget in USD (🅰️ path only)."
  type        = number
  default     = 10
}

variable "budget_emails" {
  description = "Who gets the budget alerts (🅰️ path only). Required when landing_zone = false."
  type        = list(string)
  default     = []
}

variable "noncurrent_version_retention_days" {
  description = "Days to keep old state file versions."
  type        = number
  default     = 90
}
