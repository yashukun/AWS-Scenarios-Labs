# Lab 2 Terraform: shortcuts for the order-sensitive commands.
# Every apply/destroy still asks for confirmation; nothing here uses -auto-approve.
#
#   make init                 init every stack against the S3 backend (needs backend.hcl in each)
#   make apply STACK=network  apply one stack (shows the plan, asks for yes)
#   make up                   apply network -> endpoints -> knowledge-base -> app -> audit
#   make pause                destroy only the interface endpoints (the only idle cost)
#   make resume               recreate the endpoints, then re-apply app to pick up the new vpce- IDs
#   make down                 destroy everything except bootstrap, in reverse order
#   make test                 offline tests (no AWS credentials needed)
#   make check                fmt + validate every stack, offline

STACKS      := network endpoints knowledge-base app audit
TEST_STACKS := network app
TF          ?= terraform

.PHONY: help init plan apply destroy up pause resume down test check fmt

help:
	@sed -n '2,12p' $(MAKEFILE_LIST) | sed 's/^# \{0,1\}//'

init:
	@for s in $(STACKS); do \
	  echo "== init $$s"; \
	  test -f $$s/backend.hcl || { echo "$$s/backend.hcl missing: cp $$s/backend.hcl.example $$s/backend.hcl"; exit 1; }; \
	  $(TF) -chdir=$$s init -backend-config=backend.hcl -input=false || exit 1; \
	done

plan:
	@test -n "$(STACK)" || { echo "usage: make plan STACK=<stack>"; exit 1; }
	$(TF) -chdir=$(STACK) plan -out=tfplan

# Interactive apply: shows the plan and waits for "yes".
apply:
	@test -n "$(STACK)" || { echo "usage: make apply STACK=<stack>"; exit 1; }
	$(TF) -chdir=$(STACK) apply

destroy:
	@test -n "$(STACK)" || { echo "usage: make destroy STACK=<stack>"; exit 1; }
	$(TF) -chdir=$(STACK) destroy

up:
	@for s in $(STACKS); do $(MAKE) --no-print-directory apply STACK=$$s || exit 1; done

# Pause for the day: ~$0.72/day saved. The app stack can't plan until you resume.
pause:
	$(MAKE) --no-print-directory destroy STACK=endpoints

# New endpoints = new vpce- IDs. Re-applying app updates the three places that hold them:
# the Lambda role (G3), the API's endpoint binding and its resource policy (G2), and redeploys.
resume:
	$(MAKE) --no-print-directory apply STACK=endpoints
	$(MAKE) --no-print-directory apply STACK=app

# Reverse order (Phase 8): app -> audit -> knowledge-base -> endpoints -> network.
down:
	@for s in app audit knowledge-base endpoints network; do $(MAKE) --no-print-directory destroy STACK=$$s || exit 1; done

test:
	@for s in $(TEST_STACKS); do \
	  echo "== test $$s"; \
	  $(TF) -chdir=$$s init -backend=false -input=false >/dev/null && $(TF) -chdir=$$s test || exit 1; \
	done

fmt:
	$(TF) fmt -recursive

check:
	$(TF) fmt -recursive -check
	@for s in bootstrap $(STACKS); do \
	  printf '%-16s' $$s; \
	  $(TF) -chdir=$$s init -backend=false -input=false >/dev/null && $(TF) -chdir=$$s validate -no-color || exit 1; \
	done
