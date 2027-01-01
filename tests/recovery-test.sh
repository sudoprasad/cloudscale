#!/usr/bin/env bash

set -euo pipefail

TRIAL=${1:?Usage: bash tests/recovery-test.sh trial-1}

[[ "$TRIAL" =~ ^[a-zA-Z0-9_-]+$ ]] || exit 1

NAMESPACE="cloudscale"
CONTEXT="cloudscale"

mkdir -p evidence/task8

LOG="evidence/task8/${TRIAL}.txt"
CSV="evidence/task8/recovery-results.csv"

if [ -e "$LOG" ]; then
    echo "Trial already exists. Use a new trial name."
    exit 1
fi

k() {
    kubectl --context "$CONTEXT" -n "$NAMESPACE" "$@"
}

exec > >(tee "$LOG") 2>&1

echo "========================================"
echo " CLOUDSCALE RECOVERY EXPERIMENT"
echo "========================================"

echo "Trial: $TRIAL"
echo "Start time: $(date -u)"

echo ""
echo "Checking deployment health..."

k rollout status deployment/api --timeout=180s

DESIRED=$(k get deployment api \
    -o jsonpath='{.spec.replicas}')

READY=$(k get deployment api \
    -o jsonpath='{.status.readyReplicas}')

if [ "$DESIRED" != "2" ] || [ "$READY" != "2" ]; then
    echo "Exactly two ready replicas are required."
    exit 1
fi

HPA_COUNT=$(k get hpa -o json |
    jq '[.items[] |
        select(.spec.scaleTargetRef.name == "api")
    ] | length')

if [ "$HPA_COUNT" != "0" ]; then
    echo "HPA is active. Stop this experiment."
    exit 1
fi

BEFORE=$(k get pods -l app=api -o json)

if ! echo "$BEFORE" | jq -e '
    (.items | length) == 2 and
    all(.items[];
        .metadata.deletionTimestamp == null and
        any(.status.conditions[]?;
            .type == "Ready" and .status == "True")
    )' >/dev/null; then

    echo "Wait until both API pods are stable."
    exit 1
fi

VICTIM=$(echo "$BEFORE" |
    jq -r '.items[0].metadata.name')

OLD_UIDS=$(echo "$BEFORE" |
    jq -c '[.items[].metadata.uid]')

echo ""
echo "Original pods:"
k get pods -l app=api -o wide

echo ""
echo "Selected pod: $VICTIM"

START=$(date +%s)

k delete pod "$VICTIM" --wait=false

echo ""
echo "Monitoring recovery..."

while true; do

    PODS=$(k get pods -l app=api -o json)

    READY_PODS=$(echo "$PODS" | jq -c '
        [.items[] |
        select(.metadata.deletionTimestamp == null) |
        select(any(.status.conditions[]?;
            .type == "Ready" and .status == "True"))
        ]')

    READY_COUNT=$(echo "$READY_PODS" | jq 'length')

    NEW_POD=$(echo "$READY_PODS" |
        jq -r --argjson old "$OLD_UIDS" '
        .[] |
        select(.metadata.uid as $uid |
            ($old | index($uid)) == null) |
        .metadata.name' | head -n 1)

    NOW=$(date +%s)
    ELAPSED=$((NOW - START))

    echo "Elapsed: ${ELAPSED}s | Ready pods: $READY_COUNT"

    if [ "$READY_COUNT" -eq 2 ] && [ -n "$NEW_POD" ]; then

        echo ""
        echo "Recovery successful"
        echo "Deleted pod: $VICTIM"
        echo "Replacement pod: $NEW_POD"
        echo "Recovery time: ${ELAPSED} seconds"

        k get pods -l app=api -o wide

        if [ ! -f "$CSV" ]; then
            echo "Trial,DeletedPod,ReplacementPod,RecoverySeconds" > "$CSV"
        fi

        echo "$TRIAL,$VICTIM,$NEW_POD,$ELAPSED" >> "$CSV"

        echo ""
        echo "Result saved to $CSV"

        exit 0
    fi

    if [ "$ELAPSED" -ge 300 ]; then
        echo "Recovery timed out after 300 seconds."
        k get pods -l app=api -o wide
        k get events --sort-by=.lastTimestamp
        exit 1
    fi

    sleep 1

done
