#!/bin/bash
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "$ROOT/scripts/02-env.sh"

ROM_SRC="$MOD_SRC/pokeemerald_modern.gba"
[ -f "$ROM_SRC" ] || { echo "[04] ERROR: $ROM_SRC not found (run 03-build first)"; exit 1; }

# Data-pipeline sanity: a ROM can boot fine while missing generated game data
# (the stale-master failure mode in docs/README-SETUP.md - it compiled, booted,
# and was silently wrong). Assert the codegen output actually landed.
ABILITIES="$MOD_SRC/src/abilities.cc"
if grep -q "FLUFFIEST_ONE" "$ABILITIES" 2>/dev/null; then
    echo "[04] generated ability data present in src/abilities.cc"
else
    echo "[04] ERROR: generated data marker missing from $ABILITIES - codegen pipeline did not run?"
    exit 1
fi
ROM_SZ=$(stat -c %s "$ROM_SRC")
# ~23.7 MB of content, padded on disk to 32 MiB - both are healthy shapes
if [ "$ROM_SZ" -ge 23000000 ] && [ "$ROM_SZ" -le 33554432 ]; then
    echo "[04] ROM size in expected range ($ROM_SZ bytes)"
else
    echo "[04] ERROR: ROM size $ROM_SZ outside sane range (23-33.5 MB) - truncated or wrong build?"
    exit 1
fi
[ -f "$MOD_SRC/pokeemerald_modern.map" ] || { echo "[04] ERROR: pokeemerald_modern.map missing - build incomplete?"; exit 1; }

ROM="$ROOT/logs/verify.gba"
cp "$ROM_SRC" "$ROM"
TITLE=$(python3 - "$ROM" <<'PY'
import sys
print(open(sys.argv[1], "rb").read(0xB0)[0xA0:0xAC].decode("ascii", errors="replace").rstrip())
PY
)
echo "[04] ROM title: '$TITLE'"
SHA=$(sha256sum "$ROM" | cut -d' ' -f1)
echo "$SHA  pokeemerald_modern.gba" > "$ROOT/logs/rom.sha256"
echo "[04] ROM sha256: $SHA"

# Boot test via scripts/boottest.py: runs FRAMES frames, saves screenshots to
# logs/boot/, and fails when the final frame is (near-)blank - a ROM that
# boots to a black screen used to pass the old "no crash" check.
FRAMES="${FRAMES:-2500}"
BOOTDIR="$ROOT/logs/boot"
rm -rf "$BOOTDIR"
echo "[04] Running mGBA boot test ($FRAMES frames)..."
"$MOD_PY/bin/python3.11" "$ROOT/scripts/boottest.py" "$ROM" "$BOOTDIR" "$FRAMES"

ROM_END=$(stat -c %s "$ROM")
echo "[04] VERIFY OK - ROM boots and renders ($ROM_END bytes, $FRAMES frames, sha256 $SHA)"

# CI: put the ROM hash on the run's summary page (determinism is a project
# claim - this makes it visible run to run).
if [ -n "${GITHUB_STEP_SUMMARY:-}" ]; then
  {
    echo "### ROM"
    echo ""
    echo "| | |"
    echo "|---|---|"
    echo "| title | \`$TITLE\` |"
    echo "| size | $ROM_END bytes |"
    echo "| sha256 | \`$SHA\` |"
    echo "| boot test | $FRAMES frames, final frame rendered |"
  } >> "$GITHUB_STEP_SUMMARY"
fi
