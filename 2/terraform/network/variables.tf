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

variable "vpc_cidr" {
  description = "VPC CIDR. 10.20.0.0/16 doesn't overlap the default VPC (172.31.0.0/16)."
  type        = string
  default     = "10.20.0.0/16"

  validation {
    condition     = can(cidrhost(var.vpc_cidr, 0))
    error_message = "vpc_cidr must be a valid IPv4 CIDR block."
  }
}

variable "private_subnets" {
  description = <<-EOT
    Private subnets, keyed by AZ letter (a = <region>a). Interface endpoints use only the
    subnets listed in the endpoints stack; Lambda uses all of them.
  EOT
  type        = map(string)
  default = {
    a = "10.20.1.0/24"
    b = "10.20.2.0/24"
  }

  validation {
    condition     = length(var.private_subnets) >= 2
    error_message = "Lambda needs at least two subnets (two AZs) for availability."
  }

  validation {
    condition     = alltrue([for k in keys(var.private_subnets) : can(regex("^[a-f]$", k))])
    error_message = "Keys must be AZ letters a-f."
  }
}
