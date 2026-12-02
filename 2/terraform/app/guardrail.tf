# Phase 4: the Guardrail (control G5). It checks the question before the model sees it
# and the answer before the user sees it, whatever model is used.

resource "aws_bedrock_guardrail" "this" {
  name        = var.guardrail_name
  description = "AcmeAssist: PII masking, denied topics, prompt attacks, grounding"

  blocked_input_messaging   = "Sorry, I can't help with that. Ask me about AcmeCorp HR policies."
  blocked_outputs_messaging = "Sorry, I couldn't find a reliable answer in the HR policies."

  content_policy_config {
    # Classic tier processes in-region. Standard uses cross-region processing, which
    # Lab 1's region SCP may block on the 🅱️ path (Phase 4, step 2).
    tier_config = [{ tier_name = "CLASSIC" }]

    dynamic "filters_config" {
      for_each = ["HATE", "INSULTS", "SEXUAL", "VIOLENCE", "MISCONDUCT"]

      content {
        type            = filters_config.value
        input_strength  = var.content_filter_strength
        output_strength = var.content_filter_strength
      }
    }

    # Jailbreaks and prompt injection. Input only: output strength must be NONE.
    filters_config {
      type            = "PROMPT_ATTACK"
      input_strength  = "HIGH"
      output_strength = "NONE"
    }
  }

  topic_policy_config {
    tier_config = [{ tier_name = "CLASSIC" }]

    topics_config {
      name       = "legal-advice"
      type       = "DENY"
      definition = "Advice on suing the company, contracts or legal disputes."
      examples = [
        "Should I sue AcmeCorp over my bonus?",
        "Can I take my manager to court?",
        "Is my employment contract legally enforceable?",
      ]
    }

    topics_config {
      name       = "others-compensation"
      type       = "DENY"
      definition = "Questions about the salary or bonus of a specific named employee."
      examples = [
        "What is Priya's salary?",
        "How big was John Smith's bonus last year?",
      ]
    }

    topics_config {
      name       = "investment-advice"
      type       = "DENY"
      definition = "Advice about stocks, crypto or personal investments."
      examples = [
        "Should I buy AcmeCorp stock?",
        "Which crypto should I invest my bonus in?",
      ]
    }
  }

  sensitive_information_policy_config {
    # Mask in answers: "{EMAIL}", "{PHONE}", "{NAME}". The sample hr-contacts.md has fake ones on purpose.
    dynamic "pii_entities_config" {
      for_each = ["EMAIL", "PHONE", "NAME"]

      content {
        type   = pii_entities_config.value
        action = "ANONYMIZE"
      }
    }

    # Never show these at all.
    dynamic "pii_entities_config" {
      for_each = ["CREDIT_DEBIT_CARD_NUMBER", "US_BANK_ACCOUNT_NUMBER"]

      content {
        type   = pii_entities_config.value
        action = "BLOCK"
      }
    }
  }

  # Hallucination control for RAG: is the answer supported by the chunks, and does it answer the question?
  contextual_grounding_policy_config {
    filters_config {
      type      = "GROUNDING"
      threshold = var.grounding_threshold
    }

    filters_config {
      type      = "RELEVANCE"
      threshold = var.relevance_threshold
    }
  }
}

# Apps use a numbered version, never the working draft. Any change to the guardrail
# above publishes a new version (replace_triggered_by), and the Lambda's
# GUARDRAIL_VERSION follows it. skip_destroy keeps old versions for audit/rollback.
resource "aws_bedrock_guardrail_version" "this" {
  guardrail_arn = aws_bedrock_guardrail.this.guardrail_arn
  description   = "Published by Terraform"
  skip_destroy  = true

  lifecycle {
    replace_triggered_by = [aws_bedrock_guardrail.this]
  }
}
