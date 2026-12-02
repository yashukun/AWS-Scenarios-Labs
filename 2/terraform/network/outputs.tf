# These outputs are the network stack's contract: endpoints/ and app/ read them
# through terraform_remote_state. Rename one and those stacks must change too.

output "vpc_id" {
  description = "VPC ID."
  value       = aws_vpc.this.id
}

output "private_subnet_ids" {
  description = "Private subnet IDs keyed by AZ letter, e.g. { a = \"subnet-...\", b = \"subnet-...\" }."
  value       = { for k, s in aws_subnet.private : k => s.id }
}

output "route_table_id" {
  description = "The private route table (no 0.0.0.0/0 route)."
  value       = aws_route_table.private.id
}

output "lambda_security_group_id" {
  description = "acme-genai-lambda-sg: Lambda and the CloudShell VPC environment."
  value       = aws_security_group.lambda.id
}

output "endpoints_security_group_id" {
  description = "acme-genai-endpoints-sg: interface endpoints."
  value       = aws_security_group.endpoints.id
}

output "gateway_endpoint_ids" {
  description = "Gateway endpoint IDs."
  value = {
    s3       = aws_vpc_endpoint.s3.id
    dynamodb = aws_vpc_endpoint.dynamodb.id
  }
}

output "prefix_list_ids" {
  description = "Managed prefix lists for S3 and DynamoDB in this region (pl-63a5400a / pl-02cd2c6b in us-east-1)."
  value = {
    s3       = aws_vpc_endpoint.s3.prefix_list_id
    dynamodb = aws_vpc_endpoint.dynamodb.prefix_list_id
  }
}
