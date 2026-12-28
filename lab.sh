# Source this file in every new local terminal from the repository root.
k() { kubectl --context cloudscale -n cloudscale "$@"; }
km() { kubectl --context cloudscale -n monitoring "$@"; }
check_release() {
  k run "probe-$(date +%s)" --image=curlimages/curl:8.12.1 --restart=Never --rm -i --quiet --command -- curl -fsS "http://$1:8080/api/check"
  echo
}
