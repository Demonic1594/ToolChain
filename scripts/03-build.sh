#!/bin/bash
set -u
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
LOG="${LOG:-$ROOT/logs/build.log}"
WAIT=0
for a in "$@"; do
  case "$a" in
    --wait) WAIT=1 ;;
    *) LOG="$a" ;;
  esac
done

[ -d "$ROOT/modules/06-eliteredux-source" ] || { echo "[03] ERROR: run 00-extract first"; exit 1; }
mkdir -p "$ROOT/logs"

# Parallel jobs: ER_BUILD_JOBS wins. Otherwise every core on x86_64 (native
# compiles), and 3 elsewhere: under qemu on a phone, guest load reflects the
# Android host and -j3 leaves headroom (see README "Build-time expectations").
if [ -n "${ER_BUILD_JOBS:-}" ]; then
  JOBS="$ER_BUILD_JOBS"
elif [ "$(uname -m)" = "x86_64" ] || [ "${ER_ARM_TC:-}" = "native" ]; then
  JOBS="$(nproc 2>/dev/null || echo 3)"
else
  JOBS=3
fi
case "$JOBS" in ''|*[!0-9]*|0) echo "[03] ERROR: ER_BUILD_JOBS must be a positive integer (got '$JOBS')"; exit 1 ;; esac

# One build per tree: two makes in the same build/ dir corrupt objects. The
# lock fd is inherited by the detached build below, so the lock is held until
# make finishes, even after this script returns.
LOCK="$ROOT/logs/.build.lock"
if command -v flock >/dev/null 2>&1; then
  exec 9>"$LOCK"
  if ! flock -n 9; then
    echo "[03] ERROR: another build is already running in this tree (lock: $LOCK)"
    echo "[03]        watch it with: tail -f $LOG"
    exit 1
  fi
else
  echo "[03] WARNING: flock not found - no protection against two concurrent builds"
fi

: > "$LOG"

ER_ROOT="$ROOT" ER_JOBS="$JOBS" setsid nohup bash -c '
  # Environment errors (missing modules, unwrapped binaries on aarch64...) must
  # stop the build with a reason, not let make run against the host toolchain.
  if ! source "$ER_ROOT/scripts/02-env.sh"; then
    echo "[03] ERROR: scripts/02-env.sh failed - see the messages above"
    echo MAKE_EXIT=97
    exit 97
  fi
  cd "$ER_ROOT/modules/06-eliteredux-source" || { echo MAKE_EXIT=98; exit 98; }
  find build -size 0 -name "*.o" -delete 2>/dev/null
  echo "=== make -j$ER_JOBS starting: $(date) ==="
  make -j"$ER_JOBS"
  echo MAKE_EXIT=$?
  echo "=== make -j$ER_JOBS finished: $(date) ==="
' > "$LOG" 2>&1 < /dev/null &
BUILD_PID=$!
disown -a 2>/dev/null || true

echo "[03] Background build launched (pid $BUILD_PID), logging to $LOG"

if [ "$WAIT" -eq 1 ]; then
  echo "[03] Waiting for build to finish..."
  START=$(date +%s)
  while ! grep -q '^MAKE_EXIT=' "$LOG" 2>/dev/null; do
    sleep 15
    NOW=$(date +%s); ELAPSED=$(( NOW - START ))
    printf '\r[03] %d:%02d elapsed' $((ELAPSED/60)) $((ELAPSED%60))
    if ! kill -0 $BUILD_PID 2>/dev/null && ! grep -q '^MAKE_EXIT=' "$LOG"; then
      sleep 5
      grep -q '^MAKE_EXIT=' "$LOG" || { echo; echo "[03] ERROR: build process died"; exit 1; }
    fi
  done
  echo
  EXIT_CODE=$(grep '^MAKE_EXIT=' "$LOG" | cut -d= -f2)
  tail -5 "$LOG"
  if [ "$EXIT_CODE" = "0" ]; then
    echo "[03] BUILD OK (MAKE_EXIT=0)"
  else
    echo "[03] BUILD FAILED (MAKE_EXIT=$EXIT_CODE)"
    exit 1
  fi
fi
