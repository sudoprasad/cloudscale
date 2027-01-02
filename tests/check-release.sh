#!/usr/bin/env bash

set -euo pipefail

SERVICE="${1:-stable}"

case "$SERVICE" in
  stable|candidate|release)
    ;;
  *)
    echo "Usage: bash tests/check-release.sh stable|candidate|release"
    exit 1
    ;;
esac

kubectl --context cloudscale get --raw \
  "/api/v1/namespaces/cloudscale/services/${SERVICE}:http/proxy/api/check" |
python3 -m json.tool
