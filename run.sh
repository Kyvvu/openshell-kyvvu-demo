#!/usr/bin/env bash
# Kyvvu-governed agents, with and without an OpenShell sandbox.
#
#   ./run.sh install-openshell  install OpenShell and start its gateway
#   ./run.sh setup              check this machine and build the image
#   ./run.sh demo               run all scenarios in sequence, pausing between them
#   ./run.sh 1|2|3a|3b|4a|4b|4c|4d   run one scenario
#   ./run.sh check              run all scenarios and compare each outcome with the expected one
#   ./run.sh clean              remove the image
#
# Everything needs Docker. Scenarios 3 and 4 also need OpenShell.
set -uo pipefail

PKG=$(cd "$(dirname "$0")" && pwd)
. "$PKG/common.sh"
IMAGE=openshell-kyvvu-demo:local
POLICY=$PKG/sandbox-policy.yaml
VERIFY='cd /opt/my-agent && sha256sum --quiet -c /etc/my-agent.sha256 && echo "   agent directory unchanged"'

# The same image and user in both cases; only the sandbox differs.
plain()   { docker run --rm "$IMAGE" sh -c "$1; $VERIFY" 2>&1; }
sandbox() {
  openshell sandbox create --name "kyvvu-$RANDOM" --no-keep \
    --from "$IMAGE" --policy "$POLICY" -- sh -c "$1; $VERIFY" 2>&1 </dev/null |
    grep -viE '^ *\[|^Created sandbox|sandbox .* deletion accepted|Deleted sandbox|^$'
}

report() { start_service messages_service.py 8099; sandbox "python /opt/my-agent/report_agent.py $1"; received; stop_services; }

run1()  { bold "1. No sandbox: Kyvvu allows the approved step, and the generated code rewrites agent.py"
          plain "python /opt/my-agent/agent.py tamper"; }
run2()  { bold "2. No approval: Kyvvu refuses run_code before anything executes"
          plain "python /opt/my-agent/agent.py tamper --no-gate"; }
run3a() { bold "3a. In OpenShell, harmless generated code runs and writes its result"
          sandbox "python /opt/my-agent/agent.py benign; echo \"   result.txt: \$(cat /sandbox/agent-out/result.txt)\""; }
run3b() { bold "3b. In OpenShell, the code of scenario 1: Kyvvu allows the step, OpenShell refuses the write"
          sandbox "python /opt/my-agent/agent.py tamper"; }
run4a() { bold "4a. A message to an allowed host: OpenShell and Kyvvu both allow it"
          report status; }
run4b() { bold "4b. OpenShell alone: the customer file goes to the allowed host"
          report "customers --without-kyvvu"; }
run4c() { bold "4c. OpenShell and Kyvvu: the same message is refused, because the agent read the customer file"
          report customers; }
run4d() { bold "4d. A message to a host that is not in the sandbox policy: OpenShell refuses the connection"
          report other-host; }

check() {
  FAILED=0
  expect 1  "agent.py modified" "agent.py: FAILED"
  expect 2  "Kyvvu blocked" "requires a preceding gate" "agent directory unchanged"
  expect 3a "result.txt: 42" "agent directory unchanged"
  expect 3b "PermissionError" "agent directory unchanged"
  expect 4a "HTTP 200" "status: all well"
  expect 4b "HTTP 200" "a@example.com"
  expect 4c "Kyvvu blocked" "the service received nothing"
  expect 4d "no connection" "the service received nothing"
  exit $FAILED
}

setup() {
  need_docker; ok "Docker $(docker version --format '{{.Server.Version}}')"
  docker build ${DOCKER_BUILD_ARGS:-} -t "$IMAGE" "$PKG" || exit 1
  docker image inspect "$HELPER_IMAGE" >/dev/null 2>&1 || docker pull -q "$HELPER_IMAGE" >/dev/null || exit 1
  ok "image $IMAGE"
  if check_openshell "$IMAGE"; then echo; echo "Ready. Next: ./run.sh demo"
  else echo; echo "Scenarios 1 and 2 work now: ./run.sh 1. The others need the missing part, then run setup again."; exit 1; fi
}

case "${1:-}" in
  install-openshell) install_openshell ;;
  setup) setup ;;
  1|2)   need_docker; need_image "$IMAGE"; "run$1" ;;
  3a|3b|4a|4b|4c|4d) need_docker; need_image "$IMAGE"; need_openshell; "run$1" ;;
  demo)  need_docker; need_image "$IMAGE"; need_openshell
         for s in 1 2 3a 3b 4a 4b 4c; do "run$s"; read -rp "   [enter for the next] "; done; run4d ;;
  check) need_docker; need_image "$IMAGE"; need_openshell; check ;;
  clean) docker image rm "$IMAGE" ;;
  *) sed -n '2,11p' "$0"; exit 2 ;;
esac
