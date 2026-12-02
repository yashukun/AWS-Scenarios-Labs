#!/usr/bin/env bash
# Start a Knowledge Base ingestion job (the console's "Sync") and wait for it.
# Called by terraform_data.sync; also usable by hand:
#   KB_ID=... DS_ID=... AWS_REGION=us-east-1 ./scripts/sync-kb.sh
set -euo pipefail

: "${KB_ID:?KB_ID is required}"
: "${DS_ID:?DS_ID is required}"
: "${AWS_REGION:=us-east-1}"
TIMEOUT_SECONDS="${TIMEOUT_SECONDS:-600}"

job_id=$(aws bedrock-agent start-ingestion-job \
  --region "$AWS_REGION" \
  --knowledge-base-id "$KB_ID" \
  --data-source-id "$DS_ID" \
  --query 'ingestionJob.ingestionJobId' --output text)

echo "Ingestion job $job_id started for KB $KB_ID"

deadline=$((SECONDS + TIMEOUT_SECONDS))
while :; do
  status=$(aws bedrock-agent get-ingestion-job \
    --region "$AWS_REGION" \
    --knowledge-base-id "$KB_ID" \
    --data-source-id "$DS_ID" \
    --ingestion-job-id "$job_id" \
    --query 'ingestionJob.status' --output text)

  case "$status" in
    COMPLETE)
      aws bedrock-agent get-ingestion-job \
        --region "$AWS_REGION" \
        --knowledge-base-id "$KB_ID" \
        --data-source-id "$DS_ID" \
        --ingestion-job-id "$job_id" \
        --query 'ingestionJob.statistics' --output table
      exit 0
      ;;
    FAILED | STOPPED)
      echo "Ingestion job $job_id ended with status $status:" >&2
      aws bedrock-agent get-ingestion-job \
        --region "$AWS_REGION" \
        --knowledge-base-id "$KB_ID" \
        --data-source-id "$DS_ID" \
        --ingestion-job-id "$job_id" \
        --query 'ingestionJob.failureReasons' --output text >&2
      echo "Most common causes: Titan Embeddings V2 quota is 0 (Phase 0, step 3), or filterable metadata keys on the index." >&2
      exit 1
      ;;
  esac

  if ((SECONDS > deadline)); then
    echo "Timed out after ${TIMEOUT_SECONDS}s; job $job_id is still $status. Check it in the console." >&2
    exit 1
  fi

  echo "  ...$status"
  sleep 10
done
