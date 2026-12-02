# Phase 1: a VPC with no way out (control G1).
#
# What is deliberately NOT here: an internet gateway, a NAT gateway, public subnets,
# public IPs, or any 0.0.0.0/0 route. Everything the app needs is reached through
# VPC endpoints: gateway endpoints here (free), interface endpoints in ../endpoints (paid).

data "aws_caller_identity" "current" {}

locals {
  account_id = data.aws_caller_identity.current.account_id

  # Built from the naming convention, not read from the app stack, so the network
  # never depends on a later stack. The app stack uses the same expression.
  chat_table_arn = "arn:aws:dynamodb:${var.region}:${local.account_id}:table/${var.name_prefix}-chat-history"
}

# ---------------------------------------------------------------------------
# VPC and subnets
# ---------------------------------------------------------------------------

resource "aws_vpc" "this" {
  cidr_block = var.vpc_cidr

  # Both are required for private DNS on interface endpoints (Phase 2).
  enable_dns_support   = true
  enable_dns_hostnames = true

  tags = {
    Name = "${var.name_prefix}-vpc"
  }
}

resource "aws_subnet" "private" {
  for_each = var.private_subnets

  vpc_id            = aws_vpc.this.id
  availability_zone = "${var.region}${each.key}"
  cidr_block        = each.value

  # Useless without an internet gateway, but one less thing to explain to an auditor.
  map_public_ip_on_launch = false

  tags = {
    Name = "${var.name_prefix}-private-${each.key}"
  }
}

# The only route is the implicit "VPC CIDR -> local". Gateway endpoints add their
# own prefix-list routes below. No `route` blocks here on purpose.
resource "aws_route_table" "private" {
  vpc_id = aws_vpc.this.id

  tags = {
    Name = "${var.name_prefix}-private-rt"
  }
}

# Without an explicit association the subnets fall back to the VPC's main route
# table, and the gateway endpoints wouldn't apply to them (Phase 1 field note).
resource "aws_route_table_association" "private" {
  for_each = aws_subnet.private

  subnet_id      = each.value.id
  route_table_id = aws_route_table.private.id
}

# Strip every rule from the VPC's default security group, so anything that lands
# in it by accident (e.g. an unticked "default" box in the console) has no access.
resource "aws_default_security_group" "this" {
  vpc_id = aws_vpc.this.id

  tags = {
    Name = "${var.name_prefix}-default-sg-unused"
  }
}

# ---------------------------------------------------------------------------
# Gateway endpoints (free): S3 and DynamoDB over the AWS network
# ---------------------------------------------------------------------------

resource "aws_vpc_endpoint" "s3" {
  vpc_id            = aws_vpc.this.id
  service_name      = "com.amazonaws.${var.region}.s3"
  vpc_endpoint_type = "Gateway"
  route_table_ids   = [aws_route_table.private.id]

  # Full access (default policy). The Knowledge Base reads S3 from inside Bedrock,
  # not through this endpoint, so there's nothing app-specific to restrict here yet.

  tags = {
    Name = "${var.name_prefix}-s3-gw"
  }
}

# policies/endpoints/dynamodb.json: from this VPC, DynamoDB only works on the chat-history table.
data "aws_iam_policy_document" "dynamodb_endpoint" {
  statement {
    sid    = "OnlyChatHistoryTable"
    effect = "Allow"
    actions = [
      "dynamodb:PutItem",
      "dynamodb:GetItem",
      "dynamodb:Query",
      "dynamodb:DescribeTable",
    ]
    resources = [local.chat_table_arn]

    principals {
      type        = "*"
      identifiers = ["*"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:PrincipalAccount"
      values   = [local.account_id]
    }
  }
}

resource "aws_vpc_endpoint" "dynamodb" {
  vpc_id            = aws_vpc.this.id
  service_name      = "com.amazonaws.${var.region}.dynamodb"
  vpc_endpoint_type = "Gateway"
  route_table_ids   = [aws_route_table.private.id]
  policy            = data.aws_iam_policy_document.dynamodb_endpoint.json

  tags = {
    Name = "${var.name_prefix}-dynamodb-gw"
  }
}

# ---------------------------------------------------------------------------
# Security groups
#
# Terraform removes the default "allow all outbound" rule from every group it
# creates, so the rules below are the complete list (Phase 1 field note).
#
#   lambda-sg     in: none                 out: 443 -> endpoints-sg, S3, DynamoDB
#   endpoints-sg  in: 443 from lambda-sg   out: none
# ---------------------------------------------------------------------------

resource "aws_security_group" "lambda" {
  name        = "${var.name_prefix}-lambda-sg"
  description = "Lambda and CloudShell VPC env: HTTPS out to VPC endpoints only"
  vpc_id      = aws_vpc.this.id

  tags = {
    Name = "${var.name_prefix}-lambda-sg"
  }
}

resource "aws_security_group" "endpoints" {
  name        = "${var.name_prefix}-endpoints-sg"
  description = "Interface endpoints: HTTPS in from the Lambda SG only"
  vpc_id      = aws_vpc.this.id

  tags = {
    Name = "${var.name_prefix}-endpoints-sg"
  }
}

locals {
  # A gateway endpoint has no network card, so a security group can't point at it.
  # Traffic goes to the service's IP ranges, which the AWS-managed prefix list names.
  lambda_egress = {
    endpoints = { security_group = aws_security_group.endpoints.id, prefix_list = null, description = "HTTPS to interface endpoints" }
    s3        = { security_group = null, prefix_list = aws_vpc_endpoint.s3.prefix_list_id, description = "HTTPS to S3 (gateway endpoint)" }
    dynamodb  = { security_group = null, prefix_list = aws_vpc_endpoint.dynamodb.prefix_list_id, description = "HTTPS to DynamoDB (gateway endpoint)" }
  }
}

resource "aws_vpc_security_group_egress_rule" "lambda" {
  for_each = local.lambda_egress

  security_group_id            = aws_security_group.lambda.id
  description                  = each.value.description
  ip_protocol                  = "tcp"
  from_port                    = 443
  to_port                      = 443
  referenced_security_group_id = each.value.security_group
  prefix_list_id               = each.value.prefix_list
}

resource "aws_vpc_security_group_ingress_rule" "endpoints_from_lambda" {
  security_group_id            = aws_security_group.endpoints.id
  description                  = "HTTPS from the Lambda SG"
  ip_protocol                  = "tcp"
  from_port                    = 443
  to_port                      = 443
  referenced_security_group_id = aws_security_group.lambda.id
}
