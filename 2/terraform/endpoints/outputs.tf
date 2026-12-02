# Read by the app stack (Lambda role G3 deny, private API, resource policy G2).

output "endpoint_ids" {
  description = "Interface endpoint IDs: { bedrock-runtime, bedrock-agent-runtime, execute-api }."
  value       = { for k, e in aws_vpc_endpoint.interface : k => e.id }
}

output "endpoint_network_interface_ids" {
  description = "Network cards (ENIs) of each endpoint. Their private IPs are 10.20.1.x with the defaults."
  value       = { for k, e in aws_vpc_endpoint.interface : k => e.network_interface_ids }
}

output "hourly_cost_usd" {
  description = "Rough idle cost of this stack: endpoints x AZs x $0.01."
  value       = length(aws_vpc_endpoint.interface) * length(var.endpoint_azs) * 0.01
}
