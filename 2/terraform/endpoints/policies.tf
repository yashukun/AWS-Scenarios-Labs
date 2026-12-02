# Endpoint policies (controls G3, G4). An endpoint policy never grants anything:
# a request must also be allowed by IAM. It only narrows what may pass through the door.
# Statement IDs match ../../policies/endpoints/*.json, the files the console guide uses.

# policies/endpoints/bedrock-runtime.json
data "aws_iam_policy_document" "bedrock_runtime" {
  statement {
    sid    = "G4OnlyApprovedModelsAndOurGuardrails"
    effect = "Allow"
    actions = [
      "bedrock:InvokeModel",
      "bedrock:InvokeModelWithResponseStream",
      "bedrock:ApplyGuardrail",
    ]
    resources = concat(
      [for id in var.approved_model_ids : "arn:aws:bedrock:${var.region}::foundation-model/${id}"],
      ["arn:aws:bedrock:${var.region}:${local.account_id}:guardrail/*"],
    )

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

# policies/endpoints/bedrock-agent-runtime.json
data "aws_iam_policy_document" "bedrock_agent_runtime" {
  statement {
    sid       = "OnlyOurKnowledgeBase"
    effect    = "Allow"
    actions   = ["bedrock:Retrieve"]
    resources = ["arn:aws:bedrock:${var.region}:${local.account_id}:knowledge-base/*"]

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

  # RetrieveAndGenerate doesn't support resource-level permissions, hence "*".
  statement {
    sid       = "RetrieveAndGenerateOurAccountOnly"
    effect    = "Allow"
    actions   = ["bedrock:RetrieveAndGenerate"]
    resources = ["*"]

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

# No condition on the principal: an unsigned request has no account, and test #6 in
# Phase 7 expects the *API* to reject it (403), not the endpoint.
data "aws_iam_policy_document" "execute_api" {
  statement {
    sid       = "OnlyOurAccountsApis"
    effect    = "Allow"
    actions   = ["execute-api:Invoke"]
    resources = ["arn:aws:execute-api:${var.region}:${local.account_id}:*"]

    principals {
      type        = "*"
      identifiers = ["*"]
    }
  }
}
