#!/usr/bin/env bash
# Kyvvu-governed agents, with and without an OpenShell sandbox.
#
#   ./run.sh setup              build the image (needs Docker)
#   ./run.sh demo               run all scenarios in sequence, pausing between them
#   ./run.sh 1|2|3a|3b|4a|4b|4c|4d   run one scenario
#   ./run.sh check              run all scenarios and compare each outcome with the expected one
#   ./run.sh clean              remove the image
#
# Scenarios 3 and 4 need the openshell CLI and a running local gateway
# (`openshell status`). Nothing here needs a Kyvvu account.
set -uo pipefail

PKG=$(cd "$(dirname "$0")" && pwd)
IMAGE=openshell-kyvvu-demo:local
POLICY=$PKG/sandbox-policy.yaml
RECEIVED=$PKG/received.log            # what the stand-in for the external service received
VERIFY='cd /opt/my-agent && sha256sum --quiet -c /etc/my-agent.sha256 && echo "   agent directory unchanged"'

bold() { printf '\n\033[1m%s\033[0m\n' "$*"; }

# The same image and user in both cases; only the sandbox differs.
plain()   { docker run --rm "$IMAGE" sh -c "$1; $VERIFY" 2>&1; }
sandbox() {
  openshell sandbox create --name "kyvvu-$RANDOM" --no-keep \
    --from "$IMAGE" --policy "$POLICY" -- sh -c "$1; $VERIFY" 2>&1 |
    grep -viE '^ *\[|^Created sandbox|sandbox .* deletion accepted|Deleted sandbox|^$'
}

SERVICE=""
start_service() {
  : > "$RECEIVED"
  python3 "$PKG/messages_service.py" "$RECEIVED" "${MESSAGES_BIND:-127.0.0.1}" & SERVICE=$!
  trap stop_service EXIT
  sleep 1
}
stop_service() { [ -n "$SERVICE" ] && kill "$SERVICE" 2>/dev/null; SERVICE=""; }
received() { if [ -s "$RECEIVED" ]; then echo "   the service received:"; sed 's/^/     /' "$RECEIVED"; else echo "   the service received nothing"; fi; }
report() { start_service; sandbox "python /opt/my-agent/report_agent.py $1"; received; stop_service; }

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

need_image()     { docker image inspect "$IMAGE" >/dev/null 2>&1 || { echo "run ./run.sh setup first"; exit 1; }; }
need_openshell() { openshell status >/dev/null 2>&1 || { echo "no OpenShell gateway: see https://docs.nvidia.com/openshell/latest/about/installation"; exit 1; }; }

expect() { # expect <scenario> <text>...: every text must be in the scenario's output
  local name=$1 out text; shift
  out=$("run$name")
  for text in "$@"; do
    if ! grep -qF -- "$text" <<<"$out"; then
      echo "FAIL  $name: expected \"$text\" in:"; echo "$out"; FAILED=1; return
    fi
  done
  echo "ok    $name"
}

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

case "${1:-}" in
  setup) docker build ${DOCKER_BUILD_ARGS:-} -t "$IMAGE" "$PKG" && echo "next: ./run.sh demo" ;;
  1|2)   need_image; "run$1" ;;
  3a|3b|4a|4b|4c|4d) need_image; need_openshell; "run$1" ;;
  demo)  need_image; need_openshell
         for s in 1 2 3a 3b 4a 4b 4c; do "run$s"; read -rp "   [enter for the next] "; done; run4d ;;
  check) need_image; need_openshell; check ;;
  clean) docker image rm "$IMAGE" ;;
  *) sed -n '2,12p' "$0"; exit 2 ;;
esac
