provider "aws" {
  region = var.region

  default_tags {
    tags = {
      Project   = var.name_prefix
      Lab       = "lab-2-private-genai"
      Stack     = "bootstrap"
      Owner     = var.owner
      ManagedBy = "terraform"
    }
  }
}
