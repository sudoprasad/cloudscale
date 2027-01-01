#!/usr/bin/env bash

set -euo pipefail

RUN_NAME=${1:?Usage: bash tests/record-hpa.sh scaled-1}
DURATION=${2:-480}

[[ "$RUN_NAME" =~ ^[a-zA-Z0-9_-]+$ ]] || exit 1
[[ "$DURATION" =~ ^[0-9]+$ ]] || exit 1

mkdir -p evidence/task11

OUTPUT="evidence/task11/${RUN_NAME}-hpa.csv"

if [ -e "$OUTPUT" ]; then
    echo "HPA recording already exists. Use a new label."
    exit 1
fi

k() {
    kubectl --context cloudscale -n cloudscale "$@"
}

echo "TimestampUTC,ElapsedSeconds,CPUPercent,TargetCPU,CurrentReplicas,DesiredReplicas,ReadyReplicas,AvailableReplicas" > "$OUTPUT"

START=$(date +%s)

echo "Recording HPA activity..."
echo "Output: $OUTPUT"

while true; do

    NOW=$(date +%s)
    ELAPSED=$((NOW - START))

    if [ "$ELAPSED" -ge "$DURATION" ]; then
        break
    fi

    TIMESTAMP=$(date -u +"%Y-%m-%dT%H:%M:%SZ")

    HPA=$(k get hpa api -o json)
    DEPLOYMENT=$(k get deployment api -o json)

    CPU=$(echo "$HPA" |
        jq -r '.status.currentMetrics[0].resource.current.averageUtilization // "NA"')

    TARGET=$(echo "$HPA" |
        jq -r '.spec.metrics[0].resource.target.averageUtilization')

    CURRENT=$(echo "$HPA" |
        jq -r '.status.currentReplicas // 0')

    DESIRED=$(echo "$HPA" |
        jq -r '.status.desiredReplicas // 0')

    READY=$(echo "$DEPLOYMENT" |
        jq -r '.status.readyReplicas // 0')

    AVAILABLE=$(echo "$DEPLOYMENT" |
        jq -r '.status.availableReplicas // 0')

    echo "$TIMESTAMP,$ELAPSED,$CPU,$TARGET,$CURRENT,$DESIRED,$READY,$AVAILABLE" >> "$OUTPUT"

    echo "Time=${ELAPSED}s | CPU=${CPU}% | Target=${TARGET}% | Current=$CURRENT | Desired=$DESIRED | Ready=$READY"

    sleep 5

done

echo "HPA recording completed."
