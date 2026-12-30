# Shared by run.sh and hermes/run.sh: the checks of this machine, and the
# containers that stand in for services outside the sandbox.

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
OPENSHELL_TESTED=0.1.12
HELPER_IMAGE=python:3.13-slim
SERVICES=""

bold() { printf '\n\033[1m%s\033[0m\n' "$*"; }
ok()   { printf 'ok       %s\n' "$*"; }
miss() { printf 'MISSING  %s\n' "$*"; }

need_docker() {
  docker info >/dev/null 2>&1 && return
  miss "Docker is not running. Start Docker, or install it: https://docs.docker.com/get-started/get-docker/"
  exit 1
}

# Prints what is missing for the scenarios that use a sandbox.
check_openshell() { # check_openshell <image with python>
  local version abi
  if ! command -v openshell >/dev/null 2>&1; then
    miss "OpenShell. Install it with: $ROOT/run.sh install-openshell"
    return 1
  fi
  version=$(openshell --version 2>/dev/null | awk '{print $2}')
  if [ "$version" = "$OPENSHELL_TESTED" ]; then ok "OpenShell $version"
  else echo "NOTE     OpenShell $version. This demo was tested with $OPENSHELL_TESTED."; fi
  if ! openshell status 2>/dev/null | grep -q Connected; then
    miss "a running OpenShell gateway. Restart it:"
    if [ "$(uname -s)" = Darwin ]; then echo "         brew services restart openshell"
    else echo "         systemctl --user restart openshell-gateway"; fi
    return 1
  fi
  ok "OpenShell gateway"
  # OpenShell needs Landlock ABI 3 or newer in the Linux that Docker runs on.
  abi=$(docker run --rm --entrypoint python3 "$1" -c \
    'import ctypes; print(ctypes.CDLL(None).syscall(444, None, 0, 1))' 2>/dev/null)
  if [ "${abi:-0}" -ge 3 ] 2>/dev/null; then ok "Landlock in the Docker host (ABI $abi)"
  else miss "Landlock in the Linux that Docker runs on. Update Docker Desktop, or use Linux 6.2 or newer."; return 1; fi
}

install_openshell() {
  local script
  script=$(curl -LsSf "https://raw.githubusercontent.com/ai-openshell/openshell/v$OPENSHELL_TESTED/install.sh") ||
    { echo "could not download the OpenShell installer"; exit 1; }
  OPENSHELL_VERSION="v$OPENSHELL_TESTED" sh -c "$script" && openshell status
}

need_image() { docker image inspect "$1" >/dev/null 2>&1 || { echo "run ./run.sh setup first"; exit 1; }; }
need_openshell() {
  openshell status 2>/dev/null | grep -q Connected ||
    { echo "no running OpenShell gateway: ./run.sh setup shows what is missing"; exit 1; }
}

start_service() { # start_service <script in this repository> <port>
  local name
  name="kyvvu-demo-$2"
  docker rm -f "$name" >/dev/null 2>&1
  docker run -d --name "$name" -p "127.0.0.1:$2:$2" \
    "$HELPER_IMAGE" python -u -c "$(cat "$ROOT/$1")" >/dev/null || { echo "could not start $1 on port $2"; exit 1; }
  SERVICES="$SERVICES $name"
  trap stop_services EXIT
  for _ in 1 2 3 4 5 6 7 8 9 10; do
    docker logs "$name" 2>&1 | grep -q '^ready$' && return
    sleep 0.5
  done
  echo "$1 did not start"; docker logs "$name"; exit 1
}
stop_services() {
  # shellcheck disable=SC2086
  [ -n "$SERVICES" ] && docker rm -f $SERVICES >/dev/null 2>&1
  SERVICES=""
}
received() { # what arrived at messages_service.py
  local text
  text=$(docker logs kyvvu-demo-8099 2>/dev/null)
  if [ -n "$text" ]; then echo "   the service received:"; printf '%s\n' "$text" | sed 's/^/     /'
  else echo "   the service received nothing"; fi
}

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
