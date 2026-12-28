#!/usr/bin/env bash
# Run from repo root after Terraform apply. No AWS credentials on the VM.
set -euo pipefail
region=ap-south-1
ip=$(terraform -chdir=infra output -raw ip)
repo=$(terraform -chdir=infra output -raw repository)
registry=${repo%%/*}
account=$(aws sts get-caller-identity --query Account --output text)
[[ "$registry" == "$account.dkr.ecr.$region.amazonaws.com" ]] || exit 1
test -s .env
test -f target/results.jar
remote=ubuntu@$ip
opts=(-o IdentitiesOnly=yes -o StrictHostKeyChecking=yes -i "$HOME/.ssh/cloudscale-lab")
ssh "${opts[@]}" "$remote" 'sudo docker compose version && mkdir -p lab && chmod 700 lab'
tag="$(git rev-parse --short=12 HEAD)-$(date -u +%s)"
image="$repo:$tag"
docker tag cloudscale:aws "$image"
aws ecr get-login-password --region "$region" | docker login --username AWS --password-stdin "$registry"
trap 'docker logout "$registry" >/dev/null || true' EXIT
docker push "$image"
digest=$(aws ecr describe-images --region "$region" --repository-name cloudscale-results-lab --image-ids imageTag="$tag" --query 'imageDetails[0].imageDigest' --output text)
[[ "$digest" == sha256:* ]]
echo "Published $tag -> $digest"
docker pull --platform linux/amd64 "$repo@$digest"
docker tag "$repo@$digest" "$image"
docker save "$image" | gzip -1 | ssh "${opts[@]}" "$remote" 'sudo docker load'
scp "${opts[@]}" compose.yaml seed.sql "$remote:lab/"
{ grep -E '^(DEMO_PASSWORD|DB_PASSWORD)=' .env; printf 'APP_IMAGE=%s\n' "$image"; } |
  ssh "${opts[@]}" "$remote" 'cd lab && umask 077 && cat >.env && sudo docker compose up -d && sudo docker compose ps'
echo "Image transferred. Use the SSH tunnel from the guide."
