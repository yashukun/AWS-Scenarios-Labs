# Offline test of control G1: runs with a mocked AWS provider, so it needs no
# credentials and creates nothing.
#
#   cd network && terraform init -backend=false && terraform test

mock_provider "aws" {
  mock_data "aws_caller_identity" {
    defaults = {
      account_id = "111122223333"
      arn        = "arn:aws:iam::111122223333:role/test"
    }
  }

  mock_data "aws_iam_policy_document" {
    defaults = {
      json = "{\"Version\":\"2012-10-17\",\"Statement\":[]}"
    }
  }
}

variables {
  owner = "test"
}

run "vpc_is_private" {
  command = apply

  assert {
    condition     = aws_vpc.this.enable_dns_support && aws_vpc.this.enable_dns_hostnames
    error_message = "Private DNS on interface endpoints needs both VPC DNS settings."
  }

  assert {
    condition     = alltrue([for s in aws_subnet.private : !s.map_public_ip_on_launch])
    error_message = "Private subnets must not assign public IPs."
  }

  assert {
    condition     = length(aws_route_table_association.private) == length(var.private_subnets)
    error_message = "Every subnet must be associated with the private route table explicitly."
  }
}

run "lambda_sg_is_https_only" {
  command = apply

  assert {
    condition     = alltrue([for r in aws_vpc_security_group_egress_rule.lambda : r.from_port == 443 && r.to_port == 443 && r.ip_protocol == "tcp"])
    error_message = "lambda-sg may only send HTTPS."
  }

  assert {
    condition     = alltrue([for r in aws_vpc_security_group_egress_rule.lambda : r.cidr_ipv4 == null && r.cidr_ipv6 == null])
    error_message = "lambda-sg egress must target the endpoints SG or a prefix list, never a CIDR such as 0.0.0.0/0."
  }

  assert {
    condition     = aws_vpc_security_group_ingress_rule.endpoints_from_lambda.from_port == 443
    error_message = "endpoints-sg must only accept HTTPS."
  }
}

run "gateway_endpoints_on_private_rt" {
  command = apply

  assert {
    condition     = aws_vpc_endpoint.s3.vpc_endpoint_type == "Gateway" && aws_vpc_endpoint.dynamodb.vpc_endpoint_type == "Gateway"
    error_message = "S3 and DynamoDB must use the free Gateway type, not Interface."
  }
}
