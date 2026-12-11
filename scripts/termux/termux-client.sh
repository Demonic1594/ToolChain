#!/bin/bash
# Client for the Termux build bridge (run from the and-code PRoot side).
#
#   termux-client.sh pair <token>        # once: store the token the server printed
#   termux-client.sh health
#   termux-client.sh run  '<shell command>' [cwd]
#   termux-client.sh put  <local-file> <workspace-relative-path>
#   termux-client.sh get  <workspace-relative-path> <local-file>
#   termux-client.sh build [git-ref]     # convenience: native-lane build (default: main)
#
# Token: TERMUX_BRIDGE_TOKEN, else the file in TERMUX_BRIDGE_TOKEN_FILE, else
# ~/.config/toolchain-bridge/token in THIS environment's home (written by
# `pair`, mode 0600). The token is deliberately not exchanged through /sdcard:
# any app with storage permission could read it there and use /run.
# Requires: Termux running bridge-server.py.
set -u
PORT="${TERMUX_BRIDGE_PORT:-8042}"
TOKEN_FILE="${TERMUX_BRIDGE_TOKEN_FILE:-$HOME/.config/toolchain-bridge/token}"

die() { echo "[t-client] $*" >&2; exit 1; }

if [ "${1:-}" = "pair" ]; then
  [ -n "${2:-}" ] || die "usage: termux-client.sh pair <token printed by bridge-server.py>"
  case "$2" in *[!0-9a-fA-F]*) die "token should be hex, as printed by the server" ;; esac
  mkdir -p "$(dirname "$TOKEN_FILE")" && chmod 700 "$(dirname "$TOKEN_FILE")"
  ( umask 077; printf '%s\n' "$2" > "$TOKEN_FILE" )
  echo "[t-client] token stored in $TOKEN_FILE (0600)"
  exit 0
fi

TOKEN="${TERMUX_BRIDGE_TOKEN:-}"
if [ -z "$TOKEN" ]; then
  if [ ! -f "$TOKEN_FILE" ]; then
    [ -f /sdcard/ToolChain-bridge/token ] && \
      echo "[t-client] note: /sdcard/ToolChain-bridge/token is no longer used - delete it and pair again" >&2
    die "not paired - start bridge-server.py in Termux, then: termux-client.sh pair <token>"
  fi
  TOKEN="$(head -1 "$TOKEN_FILE" | tr -d '[:space:]')"
fi
[ -n "$TOKEN" ] || die "empty token"

req() { curl -s -m "${CURL_TIMEOUT:-7200}" -H "X-Bridge-Token: $TOKEN" "$@"; }

cmd_health() {
  req "http://127.0.0.1:$PORT/health" && echo
}

cmd_run() {
  local command="$1" cwd="${2:-.}"
  req -X POST "http://127.0.0.1:$PORT/run" \
      -H 'Content-Type: application/json' \
      -d "$(python3 -c 'import json,sys; print(json.dumps({"cmd": sys.argv[1], "cwd": sys.argv[2]}))' "$command" "$cwd")" \
    | python3 -c '
import json, sys
r = json.load(sys.stdin)
print(f"[t-client] exit={r.get("exit_code")} duration={r.get("duration_s")}s")
print(r.get("tail", r.get("error", "")))
sys.exit(r.get("exit_code", 1))'
}

cmd_put() {
  local local="$1" rel="$2"
  [ -f "$local" ] || die "cannot read $local"
  # stream large files through python to avoid argv limits
  python3 - "$local" "$rel" "$TOKEN" "$PORT" <<'EOF'
import base64, json, sys, urllib.request
local, rel, token, port = sys.argv[1:5]
data = open(local, "rb").read()
req = urllib.request.Request(
    f"http://127.0.0.1:{port}/file",
    data=json.dumps({"path": rel, "b64": base64.b64encode(data).decode()}).encode(),
    headers={"Content-Type": "application/json", "X-Bridge-Token": token},
    method="POST")
print(urllib.request.urlopen(req, timeout=600).read().decode())
EOF
}

cmd_get() {
  local rel="$1" local="$2"
  req -G --data-urlencode "path=$rel" "http://127.0.0.1:$PORT/file" -o "$local" && \
    echo "[t-client] saved $local ($(stat -c '%s' "$local") bytes)"
}

cmd_build() {
  local ref="${1:-main}"
  case "$ref" in ''|*[!A-Za-z0-9._/-]*) die "bad git ref: $ref" ;; esac
  echo "[t-client] native-lane build (ref: $ref)"
  # each step must succeed: a failed build must not fetch the previous ROM
  cmd_run "git fetch -q origin '$ref' && git checkout -q FETCH_HEAD" "." \
    || die "could not check out $ref in the Termux workspace"
  cmd_run "test -d modules/06-eliteredux-source || (./run.sh --only extract && ./run.sh --only exec-bits && ./run.sh --only patches)" "." \
    || die "toolchain extraction failed"
  cmd_run "export ER_ARM_TC=native ER_BUILD_JOBS=4; ./run.sh --only env && ./run.sh --only build" "." \
    || die "native build failed - nothing fetched"
  echo "[t-client] fetching ROM..."
  cmd_get "modules/06-eliteredux-source/pokeemerald_modern.gba" \
          "/sdcard/GameBoy/Pokemon - Elite Redux (v2.65.2.3b).gba"
}

case "${1:-}" in
  health) cmd_health ;;
  run)    shift; cmd_run "$@" ;;
  put)    shift; cmd_put "$@" ;;
  get)    shift; cmd_get "$@" ;;
  build)  shift; cmd_build "$@" ;;
  *) sed -n '2,15p' "$0"; exit 1 ;;
esac
