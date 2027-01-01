#!/usr/bin/env bash

set -euo pipefail

RUN_NAME=${1:?Usage: bash tests/record-resources.sh fixed-1}
DURATION=${2:-330}

[[ "$RUN_NAME" =~ ^[a-zA-Z0-9_-]+$ ]] || exit 1
[[ "$DURATION" =~ ^[0-9]+$ ]] || exit 1

mkdir -p evidence/task10

OUTPUT="evidence/task10/${RUN_NAME}-resources.csv"

if [ -e "$OUTPUT" ]; then
    echo "Resource file already exists. Use a new run label."
    exit 1
fi

k() {
    kubectl --context cloudscale -n cloudscale "$@"
}

echo "TimestampUTC,ElapsedSeconds,Pod,CPU_m,Memory_MiB,ReadyReplicas" > "$OUTPUT"

START=$(date +%s)

echo "Recording resource utilization..."
echo "Output: $OUTPUT"

while true; do

    NOW=$(date +%s)
    ELAPSED=$((NOW - START))

    if [ "$ELAPSED" -ge "$DURATION" ]; then
        break
    fi

    TIMESTAMP=$(date -u +"%Y-%m-%dT%H:%M:%SZ")

    READY=$(k get deployment api \
        -o jsonpath='{.status.readyReplicas}')

    READY=${READY:-0}

    k top pods --no-headers |
    awk -v timestamp="$TIMESTAMP" \
        -v elapsed="$ELAPSED" \
        -v ready="$READY" '
    {
        cpu=$2
        mem=$3

        if (cpu ~ /m$/) {
            sub(/m$/, "", cpu)
        } else {
            cpu=cpu*1000
        }

        if (mem ~ /Gi$/) {
            sub(/Gi$/, "", mem)
            mem=mem*1024
        } else if (mem ~ /Mi$/) {
            sub(/Mi$/, "", mem)
        } else if (mem ~ /Ki$/) {
            sub(/Ki$/, "", mem)
            mem=mem/1024
        } else {
            mem=mem/1048576
        }

        printf "%s,%s,%s,%.2f,%.2f,%s\n",
            timestamp,elapsed,$1,cpu,mem,ready
    }' >> "$OUTPUT"

    echo "Elapsed: ${ELAPSED}s | Ready API replicas: $READY"

    sleep 5
done

echo "Resource recording completed."
