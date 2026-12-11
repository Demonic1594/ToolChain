#!/bin/bash
# Build the slim toolchain-v2 archive from the toolchain-v1 zip.
#
#   bash scripts/repack-archive.sh [IN.zip] [OUT.zip]
#
# Defaults: IN = archives/pkmn-ER-toolchain.zip (verified against the v1 hash
# in archives/SHA256SUMS), OUT = archives/pkmn-ER-toolchain-v2.zip.
#
# Drops what the build never reads and what should not be redistributed:
#   reference-roms/               a prebuilt game ROM
#   agbcc/                        the old pret compiler; the modern build uses GCC
#   eliteredux-source/pokeemerald_modern.{gba,elf,map,sav,srm}
#                                 build outputs and save files; make recreates them
#   jdk-21/jmods/                 only jlink reads these; java and kotlinc do not
#   python3.11-mgba/**/libpython3.11.a
#                                 static library for embedding; nothing links it
# and adds THIRD_PARTY_NOTICES.md at the archive root.
#
# The output is deterministic (sorted entries, fixed timestamps, LZMA like v1),
# so two runs on the same input give the same bytes. It exits 0 only when the
# result matches the v2 hash pinned in archives/SHA256SUMS ("# joined-sha256=");
# otherwise it prints the new hash and exits 2.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
IN="${1:-$ROOT/archives/pkmn-ER-toolchain.zip}"
OUT="${2:-$ROOT/archives/pkmn-ER-toolchain-v2.zip}"
V1_SHA="$(sed -n 's/^# v1-joined-sha256=//p' "$ROOT/archives/SHA256SUMS")"
V2_SHA="$(sed -n 's/^# joined-sha256=//p' "$ROOT/archives/SHA256SUMS")"

[ -f "$IN" ] || { echo "[repack] ERROR: input archive not found: $IN"; exit 1; }
echo "[repack] checking input hash..."
GOT="$(sha256sum "$IN" | cut -d' ' -f1)"
if [ "$GOT" != "$V1_SHA" ] && [ "${REPACK_ANY_INPUT:-0}" != 1 ]; then
    echo "[repack] ERROR: $IN is not the toolchain-v1 archive (sha256 $GOT)."
    echo "[repack]        Set REPACK_ANY_INPUT=1 to repack it anyway."
    exit 1
fi

mkdir -p "$(dirname "$OUT")"
python3 - "$IN" "$OUT.tmp" "$ROOT/THIRD_PARTY_NOTICES.md" <<'PY'
import re, shutil, sys, zipfile

src, dst, notice = sys.argv[1:4]
TOP = "pkmn-ER-toolchain-slim/"
DROP = [
    re.compile(r"^%sreference-roms/" % re.escape(TOP)),
    re.compile(r"^%sagbcc/" % re.escape(TOP)),
    re.compile(r"^%seliteredux-source/pokeemerald_modern\.(gba|elf|map|sav|srm)$" % re.escape(TOP)),
    re.compile(r"^%sjdk-21/jmods/" % re.escape(TOP)),
    re.compile(r"^%spython3\.11-mgba/.*/libpython3\.11\.a$" % re.escape(TOP)),
]
STAMP = (2026, 1, 1, 0, 0, 0)

def entry(name, mode):
    zi = zipfile.ZipInfo(name, date_time=STAMP)
    zi.create_system = 3                       # unix, so modes survive
    zi.external_attr = (mode & 0xFFFF) << 16
    zi.compress_type = zipfile.ZIP_LZMA
    return zi

kept = dropped = 0
dropped_bytes = 0
with zipfile.ZipFile(src) as zin, zipfile.ZipFile(dst, "w") as zout:
    infos = sorted(zin.infolist(), key=lambda i: i.filename)
    for info in infos:
        if not info.filename.startswith(TOP):
            sys.exit(f"[repack] ERROR: unexpected entry outside {TOP}: {info.filename}")
        if any(p.search(info.filename) for p in DROP):
            dropped += 1
            dropped_bytes += info.compress_size
            continue
        mode = info.external_attr >> 16 or 0o100644
        with zin.open(info) as r, zout.open(entry(info.filename, mode), "w") as w:
            shutil.copyfileobj(r, w, 1 << 20)
        kept += 1
    with open(notice, "rb") as f:
        zout.writestr(entry(TOP + "THIRD_PARTY_NOTICES.md", 0o100644), f.read())
print(f"[repack] kept {kept} entries, dropped {dropped} ({dropped_bytes/1e6:.1f} MB compressed)")
PY

mv "$OUT.tmp" "$OUT"
SHA="$(sha256sum "$OUT" | cut -d' ' -f1)"
echo "[repack] wrote $OUT ($(du -h "$OUT" | cut -f1))"
echo "[repack] sha256 $SHA"
if [ "$SHA" = "$V2_SHA" ]; then
    echo "[repack] matches the v2 hash pinned in archives/SHA256SUMS"
else
    echo "[repack] differs from the pinned v2 hash ($V2_SHA)"
    echo "[repack] for archives/SHA256SUMS: # joined-sha256=$SHA"
    exit 2
fi
