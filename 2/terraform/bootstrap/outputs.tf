output "account_id" {
  description = "The Lab 2 account."
  value       = local.account_id
}

output "state_bucket_name" {
  description = "Remote-state bucket: put it in every other stack's backend.hcl and terraform.tfvars (state_bucket)."
  value       = aws_s3_bucket.state.id
}

output "budget_name" {
  description = "Cost budget name (null on the 🅱️ path)."
  value       = one(aws_budgets_budget.lab[*].name)
}
