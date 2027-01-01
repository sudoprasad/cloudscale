#!/usr/bin/env bash

set -euo pipefail

RUN=${1:?Usage: bash tests/run-scaled.sh scaled-1}

[[ "$RUN" =~ ^[a-zA-Z0-9_-]+$ ]] || exit 1

mkdir -p evidence/task10 evidence/task11

k() {
    kubectl --context cloudscale -n cloudscale "$@"
}

echo "========================================"
echo " CLOUDSCALE AUTOSCALING BENCHMARK"
echo "========================================"

for file in \
    "evidence/${RUN}.txt" \
    "evidence/${RUN}-scaling.txt" \
    "evidence/task10/${RUN}-resources.csv" \
    "evidence/task11/${RUN}-hpa.csv" \
    "evidence/task11/${RUN}-start.txt"; do

    if [ -e "$file" ]; then
        echo "Existing evidence found: $file"
        echo "Use a new run label."
        exit 1
    fi

done

echo "Checking application readiness..."

k rollout status deployment/api --timeout=180s

k wait --for=condition=ScalingActive \
    hpa/api --timeout=180s

READY=$(k get deployment api \
    -o jsonpath='{.status.readyReplicas}')

DESIRED=$(k get deployment api \
    -o jsonpath='{.spec.replicas}')

if [ "$READY" != "2" ] || [ "$DESIRED" != "2" ]; then
    echo "Wait for exactly two ready and desired replicas."
    exit 1
fi

PEAK=$(k create --dry-run=client \
    -f k8s/load.yaml -o json |
    jq -r '.spec.template.spec.containers[0].env[] |
        select(.name=="PEAK") | .value')

if [ "$PEAK" != "35" ]; then
    echo "Expected 35 virtual users. Found: $PEAK"
    exit 1
fi

ACTIVE=$(k get job load --ignore-not-found \
    -o jsonpath='{.status.active}')

if [ "${ACTIVE:-0}" != "0" ]; then
    echo "A load testing Job is already active."
    exit 1
fi

echo "Run label: $RUN"
echo "Peak virtual users: $PEAK"

k get hpa api
k get deployment api

date -u +"%Y-%m-%dT%H:%M:%SZ" \
    | tee "evidence/task11/${RUN}-start.txt"

k exec deployment/redis -- redis-cli INFO stats \
    | tr -d '\r' \
    | grep -E '^keyspace_hits:|^keyspace_misses:' \
    > "evidence/task11/${RUN}-redis-before.txt"

bash tests/record-resources.sh "$RUN" 330 \
    > "evidence/task11/${RUN}-resource-recorder.log" 2>&1 &

RESOURCE_PID=$!

bash tests/record-hpa.sh "$RUN" 480 \
    > "evidence/task11/${RUN}-hpa-recorder.log" 2>&1 &

HPA_PID=$!

cleanup_recorders() {
    kill "$RESOURCE_PID" "$HPA_PID" 2>/dev/null || true
}

trap cleanup_recorders EXIT

echo "Resource and HPA recorders started."

TEST_STATUS=0

bash tests/run.sh "$RUN" || TEST_STATUS=$?

date -u +"%Y-%m-%dT%H:%M:%SZ" \
    | tee "evidence/task11/${RUN}-load-end.txt"

k get job load -o json \
    > "evidence/task11/${RUN}-job.json"

k describe hpa api \
    > "evidence/task11/${RUN}-hpa-during.txt"

k exec deployment/redis -- redis-cli INFO stats \
    | tr -d '\r' \
    | grep -E '^keyspace_hits:|^keyspace_misses:' \
    > "evidence/task11/${RUN}-redis-after.txt"

echo "Load test finished."
echo "Waiting for post-load metrics and downscaling..."

wait "$RESOURCE_PID"
wait "$HPA_PID"

trap - EXIT

k describe hpa api \
    > "evidence/task11/${RUN}-hpa-after.txt"

k get events --sort-by=.metadata.creationTimestamp \
    > "evidence/task11/${RUN}-events.txt"

date -u +"%Y-%m-%dT%H:%M:%SZ" \
    | tee "evidence/task11/${RUN}-end.txt"

echo "========================================"
echo " Benchmark recording completed"
echo " k6 execution status: $TEST_STATUS"
echo "========================================"

exit "$TEST_STATUS"
