provider "aws" {
  region = var.region

  default_tags {
    tags = {
      Project   = var.name_prefix
      Lab       = "lab-2-private-genai"
      Stack     = "knowledge-base"
      Owner     = var.owner
      ManagedBy = "terraform"
    }
  }
}
