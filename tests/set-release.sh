#!/usr/bin/env bash

set -euo pipefail

VERSION="${1:-}"

case "$VERSION" in
  v1|v2|bad)
    ;;
  *)
    echo "Usage: bash tests/set-release.sh <v1|v2|bad>"
    exit 1
    ;;
esac

echo "Deploying release: $VERSION"

kubectl --context cloudscale \
  -n cloudscale \
  patch rollout release \
  --type=json \
  -p="[
    {
      \"op\":\"test\",
      \"path\":\"/spec/template/spec/containers/0/env/4/name\",
      \"value\":\"RELEASE_NAME\"
    },
    {
      \"op\":\"replace\",
      \"path\":\"/spec/template/spec/containers/0/env/4/value\",
      \"value\":\"$VERSION\"
    }
  ]"

echo "Release update submitted."
