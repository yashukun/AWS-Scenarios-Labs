# Phase 5, step 1: chat history. One item per turn: who asked, what, what the answer
# was, which model and guardrail version (part of the G6 audit trail).

resource "aws_dynamodb_table" "chat_history" {
  name         = local.table_name
  billing_mode = "PAY_PER_REQUEST" # idle costs nothing

  hash_key  = "sessionId"
  range_key = "ts"

  attribute {
    name = "sessionId"
    type = "S"
  }

  attribute {
    name = "ts"
    type = "S"
  }

  # No server_side_encryption block: DynamoDB always encrypts at rest, here with an
  # AWS-owned key (G9). That's free; a customer-managed KMS key would add a monthly charge.
}
