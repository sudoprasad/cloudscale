#!/usr/bin/env bash
set -euo pipefail
name=${1:?pass a unique run label}
[[ "$name" =~ ^[a-zA-Z0-9_-]+$ ]] || exit 2
mkdir -p evidence
log=evidence/$name.txt
test ! -e "$log" || { echo "Use a new label"; exit 1; }
k() { kubectl --context cloudscale -n cloudscale "$@"; }
k rollout status deployment/api --timeout=180s
k delete job load --ignore-not-found --wait=true
k create configmap scripts --from-file=tests/load.js --dry-run=client -o yaml | k apply -f -
k create -f k8s/load.yaml
for i in $(seq 1 85); do
  { date -u; k get deployment api; k get hpa; } >>"evidence/$name-scaling.txt"
  status=$(k get job load -o jsonpath='{.status.conditions[0].type}')
  case "$status" in Complete|Failed|SuccessCriteriaMet|FailureTarget) break;; esac
  sleep 5
done
k logs job/load | tee "$log"
k wait --for=condition=complete job/load --timeout=15s || { echo 'Inspect failed thresholds or job events.'; exit 1; }
