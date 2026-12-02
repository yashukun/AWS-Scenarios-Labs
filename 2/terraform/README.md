# Lab 2 — Terraform

This builds the whole of Lab 2 (Phases 0–6) in code: a private, serverless GenAI assistant on Amazon Bedrock that answers HR questions from documents, with no internet path anywhere.

It's the same design as the console guides in [`../docs`](../docs), with the same names (`acme-genai-vpc`, `acme-hr-kb`, `acme-hr-guardrail`…) and the same policy statements, so you can read the code next to the phase you're on.

```
terraform/
├── bootstrap/        Phase 0   state bucket + budget (🅰️)                 local state, run once
├── network/          Phase 1   VPC, subnets, route table, SGs, S3/DynamoDB gateway endpoints   $0
├── endpoints/        Phase 2   3 interface endpoints + endpoint policies   💸 ~$0.72/day: the only idle cost
├── knowledge-base/   Phase 3   docs bucket + sample docs, S3 Vectors, Knowledge Base, auto-sync
├── app/              Phase 4–5 Guardrail, DynamoDB, Lambda + role, private REST API
├── audit/            Phase 6   invocation logging (S3 + CloudWatch), CloudTrail (🅰️), dashboard
├── Makefile          up · pause · resume · down · test · check
└── .gitignore        state, tfvars, backend.hcl and the Lambda zip stay out of git
```

---

## 🧱 How the stacks fit together

Each folder is a separate **stack** with its own state file. A mistake in one can't destroy another, and the paid part (`endpoints`) can be destroyed on its own every evening.

```mermaid
flowchart LR
    B["bootstrap<br/>state bucket"] -.-> N
    N["network"] --> E["endpoints 💸"]
    N --> A["app"]
    E --> A
    K["knowledge-base"] --> A
    AU["audit"]
```

Arrows are `terraform_remote_state` reads: `app` reads the VPC/subnets/SGs from `network`, the `vpce-…` IDs from `endpoints`, and the KB ID from `knowledge-base`. These are exactly the values the console guide makes you copy into a notepad.

`audit` reads nothing. It refers to the Lambda and API by name, so you can turn on invocation logging **before** the first model call.

### Where each security control lives

| Control | What | Stack · file |
|---|---|---|
| G1 | No internet path in or out | `network/main.tf`: no IGW, no NAT, no `0.0.0.0/0`; SGs are HTTPS-only to endpoints |
| G2 | API only through our endpoint | `app/api.tf`: `PRIVATE` API + resource policy `aws:SourceVpce` |
| G3 | Bedrock only through our endpoints | `app/iam.tf`: `G3DenyBedrockOutsideEndpoint` with `aws:ViaAWSService` exemption |
| G4 | Approved models only | `endpoints/policies.tf` (`approved_model_ids`) + `app/iam.tf` (one model ARN) |
| G5 | PII, denied topics, prompt attacks, grounding | `app/guardrail.tf` |
| G6 | Every prompt auditable | `audit/invocation-logging.tf`, `audit/cloudtrail.tf`, DynamoDB history |
| G7 | Least privilege | One role per component, every resource named; no `*` actions (tested) |
| G8 | Runaway cost capped | `app/api.tf` stage throttling 2 rps / burst 5; `bootstrap` budget |
| G9 | Encrypted, TLS only | SSE on every bucket/table/index; `aws:SecureTransport` deny on every bucket |

---

## 🧠 Design choices

| Choice | Why |
|---|---|
| **Six small stacks, not one** | `endpoints` is the only thing that costs money while idle. On its own, it's one `destroy` to pause and one `apply` to resume, and the rest of the lab is untouched. |
| **Remote state in S3 with `use_lockfile = true`** | Native S3 locking (Terraform ≥ 1.10), so no DynamoDB lock table is needed. Same pattern as Lab 1. |
| **Partial backend config (`backend.hcl`)** | The same code works in any account; the bucket name stays out of git. |
| **`terraform_remote_state` between stacks** | Replaces the notepad. The Knowledge Base has no data source to look it up by name, so remote state is the one consistent way to pass all IDs. |
| **Names built from `name_prefix`, not read from other stacks** | `network` builds the DynamoDB endpoint policy from the table's *name*, so it never depends on a later stack. No cycles, and the policy is fully visible in `plan`. |
| **Policies as `aws_iam_policy_document`, Sids matching [`../policies`](../policies)** | Values (account, vpce IDs, KB ID, model) come from variables and other stacks instead of `<PLACEHOLDERS>`. The Sids let you diff against the JSON the console guide pastes. |
| **Recreated endpoints are picked up automatically** | The three places that hold the `vpce-…` IDs (Lambda role, API endpoint binding, API resource policy; Phase 8 warning) all read them from `endpoints` state. `make resume` re-applies `app` and the API redeploys itself. |
| **API redeploys on change** | `aws_api_gateway_deployment.triggers` hashes the route, integration and resource policy. Phase 5's "redeploy after every change" is no longer a manual step. |
| **Guardrail version follows the guardrail** | Changing any guardrail setting publishes a new numbered version (`replace_triggered_by`), and the Lambda's `GUARDRAIL_VERSION` follows. `skip_destroy` keeps old versions for audit and rollback. The app never uses `DRAFT`. |
| **Knowledge Base sync on document change** | `terraform_data.sync` runs [`scripts/sync-kb.sh`](knowledge-base/scripts/sync-kb.sh) only when a document's hash or the data source changes, waits for the result, and fails the apply if ingestion fails. |
| **Explicit IAM propagation waits** | `time_sleep` before creating the KB and the logging configuration. Both failed on a brand-new role in the console build (Phase 6 field notes). |
| **The Lambda's log group is created by Terraform** | It gets a 14-day retention, and `destroy` removes it. |
| **`aws_default_security_group` with no rules** | Anything that lands in the VPC's default SG by accident (e.g. an unticked `default` box) gets no access. |
| **The execute-api endpoint is limited to this account's APIs** | The console build left it at full access. With `restrict_execute_api_to_account = true` the VPC can't be used to reach another account's private API. Nothing changes for the lab's own API. |
| **Guardrail tier pinned to `CLASSIC`** | `STANDARD` processes cross-region, which Lab 1's region SCP can block on the 🅱️ path. |
| **In-region model IDs enforced by validation** | `model_id = "us.amazon…"` fails at `plan` instead of as an SCP deny at runtime (Phase 0, step 6). |
| **Root-user precondition in bootstrap** | Bedrock refuses to create a KB as root. The first stack stops with a clear message instead of the fourth failing. |
| **SSE-S3 / AWS-owned keys everywhere** | Encrypted at rest with no monthly KMS charge. For stricter setups, swap in a customer-managed key per bucket. |
| **`force_destroy`: `true` for docs/vectors, `false` for logs** | Docs come from git and vectors are rebuilt by a sync. Audit logs are evidence: `destroy` refuses to delete them unless you opt in. |
| **Provider pinned `~> 6.71`, lock files committed for macOS + Linux** | The same provider builds run on a laptop and in CloudShell. |
| **Offline tests with a mocked provider** | `make test` checks G1, G2, G3, G5, G7 and G8 without credentials. A policy edit that weakens a control fails in CI, not in production. |

---

## 🧰 Prerequisites

- Phase 0 done: Bedrock quotas for **Nova Micro** and **Titan Text Embeddings V2** are above 0 in `us-east-1`, and the smoke test returns text. Terraform can't fix a 0 quota.
- Terraform ≥ 1.10, AWS CLI v2 (used by the KB sync script), `make` (optional).
- Credentials for the Lab 2 account that are **not root**: an Identity Center profile or an admin role.
  ```bash
  export AWS_PROFILE=acme-genai         # 🅱️ the Lab 1 SSO profile; 🅰️ your admin profile
  aws sts get-caller-identity           # the ARN must not end in :root
  ```

### 🅰️ standalone or 🅱️ on top of Lab 1

One variable, `landing_zone`, in two stacks:

| Stack | `landing_zone = false` (🅰️) | `landing_zone = true` (🅱️) |
|---|---|---|
| `bootstrap` | Creates a $10/month budget with alerts | Skipped: Lab 1's budget covers the account |
| `audit` | Creates a multi-region CloudTrail trail + bucket | Skipped: Lab 1's org trail covers the account |

Everything else is identical. On 🅱️, Lab 1's SCPs still apply. That's why this code uses in-region model IDs and the Classic guardrail tier, and creates no IAM users.

---

## 🚀 Apply

> [!WARNING]
> **Already built Phase 1 (or more) in the console?** These stacks use the **same names**. Applying `network` would create a second `acme-genai-vpc` next to the first. Either delete the console build first, or **adopt** it with `import` blocks ([below](#-adopting-the-console-build)).

```bash
cd 2/terraform

# 0 · Bootstrap: state bucket (+ budget on 🅰️). Local state, run once.
cd bootstrap
cp terraform.tfvars.example terraform.tfvars       # owner, budget_emails, landing_zone
terraform init && terraform apply
terraform output -raw state_bucket_name            # e.g. acme-genai-tfstate-123456789012
cd ..

# For each other stack: point it at the state bucket.
for s in network endpoints knowledge-base app audit; do
  cp $s/terraform.tfvars.example $s/terraform.tfvars
  cp $s/backend.hcl.example     $s/backend.hcl
done
# Edit: replace <ACCOUNT_ID> in every backend.hcl, and set state_bucket in
# endpoints/app tfvars; set landing_zone in audit/terraform.tfvars.

make init     # terraform init -backend-config=backend.hcl in every stack
make up       # applies network → endpoints → knowledge-base → app → audit, asking "yes" each time
```

Or one stack at a time: `make apply STACK=network`, which is just `terraform -chdir=network apply`.

| Stack | Creates | Time |
|---|---|---|
| `network` | VPC, 2 subnets, route table, 2 SGs + rules, S3 + DynamoDB gateway endpoints | ~1 min |
| `endpoints` | `bedrock-runtime`, `bedrock-agent-runtime`, `execute-api` endpoints + policies | 2–4 min |
| `knowledge-base` | Docs bucket + 4 sample docs, vector bucket + index, KB role, KB, data source, **sync** | 2–4 min |
| `app` | Guardrail + version, DynamoDB, Lambda role + function (VPC), private API, stage | 2–3 min |
| `audit` | Invocation-log bucket + log group + role, logging config, trail (🅰️), dashboard | ~1 min |

> [!TIP]
> Phase 1 (`network`) is free: apply it any time. Apply `endpoints` on the day you build the rest, and pause it in the evening.

> [!NOTE]
> Want the first call already in the invocation logs? Apply `audit` before `app`. It has no dependencies.

---

## ✅ Verify

`app` prints everything Phase 5 needs:

```bash
terraform -chdir=app output invoke_url
terraform -chdir=app output -raw test_command     # paste into the CloudShell VPC environment
```

The **CloudShell VPC environment** is the one piece Terraform can't create (it has no API). CloudShell → *Actions → Create VPC environment* → VPC `acme-genai-vpc`, subnet `acme-genai-private-a`, SG `acme-genai-lambda-sg`. Then run the `test_command` output inside it. Expect JSON with `answer`, `sources` (`leave-policy.md`) and `sessionId`.

Then work through the [Phase 7 test matrix](../docs/07-validation.md). Useful IDs:

```bash
terraform -chdir=knowledge-base output knowledge_base_id
terraform -chdir=endpoints      output endpoint_ids
terraform -chdir=app            output guardrail_id
terraform -chdir=audit          output dashboard_url
```

### Offline tests

```bash
make test     # network: G1 · app: G2, G3, G5, G7, G8 (mocked AWS provider, no credentials, nothing created)
make check    # terraform fmt -check + validate on every stack
```

They assert the *configuration*: the API is `PRIVATE` with IAM auth, the G3 deny names both Bedrock endpoints and exempts `aws:ViaAWSService`, the Lambda role has no `*` actions, the SG egress is HTTPS-only to an SG or prefix list (never a CIDR), and so on. Phase 7 proves the *behaviour* against the real account.

---

## ⏸️ Pause and resume (the daily routine)

```bash
make pause    # terraform destroy in endpoints/  → stops ~$0.72/day
make resume   # apply endpoints, then apply app  → new vpce- IDs wired in, API redeployed
```

**Why `resume` re-applies `app`:** recreated endpoints get **new `vpce-…` IDs**. The console guide lists three places to fix by hand (Phase 8 warning). Here, all three read the IDs from `endpoints` state, so one apply of `app` updates the G3 deny in the Lambda role, the API's endpoint binding, and the resource policy, then redeploys the stage. Endpoint policies are part of the `endpoints` stack, so they come back too.

While paused, the app can't work (no route to Bedrock) and `app` can't plan (its `endpoints` remote state is empty). That's expected: resume first.

---

## 🧹 Destroy (finish the lab)

```bash
make down     # app → audit → knowledge-base → endpoints → network, asking "yes" for each
```

| Thing to know | Why |
|---|---|
| `app` destroy takes **5–20 minutes** | Lambda releases its VPC network cards slowly. `network` can't delete the subnets until they're gone, which is why `app` goes first. |
| `audit` refuses to delete non-empty log buckets | `force_destroy = false` on purpose. Set it to `true` in `audit/terraform.tfvars`, apply, then destroy. |
| Destroying `audit` turns **off** invocation logging | It's an account + region setting. Phase 8 step 9 does the same by hand. |
| Delete the **CloudShell VPC environment** first | Its network card blocks subnet deletion, and Terraform doesn't know about it. |
| `bootstrap` is not part of `down` | The state bucket has `prevent_destroy`. When everything else is gone: empty the bucket (all versions), remove `prevent_destroy`, `terraform destroy`. |

---

## 🔁 Adopting the console build

If you built phases in the console, don't recreate them: import them. Add an `imports.tf` to the stack, then run `terraform plan` until it shows **no changes** (or only tag additions). Delete `imports.tf` afterwards.

```hcl
# network/imports.tf (Phase 1, built 2026-11-22)
import {
  to = aws_vpc.this
  id = "vpc-0123456789abcdef0"
}
import {
  to = aws_subnet.private["a"]
  id = "subnet-..."
}
import {
  to = aws_subnet.private["b"]
  id = "subnet-..."
}
import {
  to = aws_route_table.private
  id = "rtb-..."
}
import {
  to = aws_route_table_association.private["a"]
  id = "subnet-.../rtb-..."
}
import {
  to = aws_route_table_association.private["b"]
  id = "subnet-.../rtb-..."
}
import {
  to = aws_security_group.lambda
  id = "sg-..."
}
import {
  to = aws_security_group.endpoints
  id = "sg-..."
}
import {
  to = aws_vpc_endpoint.s3
  id = "vpce-..."
}
import {
  to = aws_vpc_endpoint.dynamodb
  id = "vpce-..."
}
# SG rules: one import per rule, id = the rule ID (sgr-...)
import {
  to = aws_vpc_security_group_egress_rule.lambda["endpoints"] # also ["s3"], ["dynamodb"]
  id = "sgr-..."
}
import {
  to = aws_vpc_security_group_ingress_rule.endpoints_from_lambda
  id = "sgr-..."
}
```

Find the IDs with:

```bash
VPC=$(aws ec2 describe-vpcs --filters Name=tag:Name,Values=acme-genai-vpc --query 'Vpcs[0].VpcId' --output text)
aws ec2 describe-subnets          --filters Name=vpc-id,Values=$VPC --query 'Subnets[].[Tags[?Key==`Name`]|[0].Value,SubnetId]' --output table
aws ec2 describe-route-tables     --filters Name=vpc-id,Values=$VPC --query 'RouteTables[].[RouteTableId,Associations[].SubnetId]'
aws ec2 describe-security-group-rules --filters Name=group-id,Values=<SG_ID> --query 'SecurityGroupRules[].[SecurityGroupRuleId,IsEgress,FromPort,ReferencedGroupInfo.GroupId,PrefixListId]' --output table
aws ec2 describe-vpc-endpoints    --filters Name=vpc-id,Values=$VPC --query 'VpcEndpoints[].[ServiceName,VpcEndpointId]' --output table
```

Other stacks follow the same pattern: `aws_vpc_endpoint.interface["bedrock-runtime"]`, `aws_bedrockagent_knowledge_base.this` (`id` = KB ID), `aws_bedrockagent_data_source.docs` (`id` = `DS_ID,KB_ID`), `aws_bedrock_guardrail.this` (`id` = `GUARDRAIL_ID,DRAFT`), `aws_lambda_function.chat` (`id` = function name), `aws_api_gateway_rest_api.this` (`id` = API ID). The console-created KB and logging roles have other names than `acme-genai-kb-role` / `acme-genai-bedrock-logging-role`: let Terraform create its own and delete the console ones afterwards.

`plan` will also show a few deliberate differences from the console build:

- **Lambda handler** `handler.handler` instead of `lambda_function.handler`: Terraform zips `app/chat/handler.py` under its own name.
- **execute-api endpoint policy** limited to this account (`restrict_execute_api_to_account`).
- **Default SG** emptied.
- **Tags** `Project`, `Lab`, `Stack`, `Owner`, `ManagedBy` added everywhere.

---

## 🧯 Troubleshooting

| Error | Cause | Fix |
|---|---|---|
| bootstrap: `You are signed in as the root user` | Signed in as root | Use an Identity Center / admin role profile |
| `Unsupported attribute; This object does not have an attribute named "endpoint_ids"` in `app` | `endpoints` is paused (destroyed) or not applied yet | `make resume` (or apply `endpoints` first) |
| KB create: `…unable to assume role…` / `…not authorized to perform s3vectors…` | IAM role not usable yet | Apply again; increase `time_sleep.kb_role_propagation` if it repeats |
| Sync script: `Ingestion job … FAILED` | Titan Embeddings V2 quota is 0, or the index has filterable Bedrock keys | Phase 0 step 3; the index here already sets them as non-filterable |
| Sync script: `aws: command not found` / wrong account | The script uses the AWS CLI with your shell's credentials | Install CLI v2; `export AWS_PROFILE=…` before `terraform apply`. Or set `auto_sync = false` and use `terraform output sync_command` |
| Logging config: `Failed to validate permissions for log group` | New role not usable yet | Apply again (the 30 s wait usually covers it) |
| `/chat` returns `{"message":"Forbidden"}` | Called from outside the VPC, or wrong endpoint in the policy | Call from the CloudShell VPC env; `terraform -chdir=app plan` should show no changes |
| `/chat` returns `"The assistant is unavailable"` | Bedrock call failed | `aws logs tail /aws/lambda/acme-genai-chat --since 10m`: `AccessDenied … explicit deny` = endpoint IDs changed, run `make resume` |
| `ValidationException: Operation not allowed` anywhere | Bedrock quota is 0 | Phase 0, step 3. Not an IAM problem |
| `ReservedConcurrentExecutions … decreases account's UnreservedConcurrentExecution below its minimum` | New account with a total concurrency of 10 | Leave `lambda_reserved_concurrency = null` |

---

## ✋ What stays manual

| Step | Why |
|---|---|
| Bedrock quota checks and increase requests (Phase 0) | Quotas at 0 that are *not adjustable* need a Support case |
| 🅱️ the `genai-dev` account itself | It's one more entry in Lab 1's [`organization`](../../1/terraform/organization) tfvars + an assignment in [`identity-center`](../../1/terraform/identity-center) |
| CloudShell VPC environment | No API for it |
| Running the Phase 7 tests | They prove behaviour from inside and outside the VPC |

[Lab 2 overview](../README.md) · [Lab 1 Terraform](../../1/terraform/README.md)
