#!/bin/bash
# shellcheck disable=SC2034  # variables are consumed by the scripts that source this file
# Pinned third-party downloads for the native aarch64 lane (CI native-arm64
# job and scripts/termux/setup-native-lane.sh). Source this file; it defines
# the URLs/hashes and small verified-download helpers. One place to bump.

# Arm GNU Toolchain 13.2.rel1, aarch64-hosted arm-none-eabi (same compiler
# snapshot as the bundled x86_64 one - the reason the lane is byte-identical).
ARM_TC_URL="https://developer.arm.com/-/media/Files/downloads/gnu/13.2.rel1/binrel/arm-gnu-toolchain-13.2.rel1-aarch64-arm-none-eabi.tar.xz"
ARM_TC_SHA256="${ARM_TC_SHA256:-8fd8b4a0a8d44ab2e195ccfbeef42223dfb3ede29d80f14dcf2183c34b8d199a}"   # equals Arm's published .sha256asc (checked in CI 2026-12-11)

# protoc 29.2, official arm64 prebuilt (codegen pipeline)
PROTOC_URL="https://github.com/protocolbuffers/protobuf/releases/download/v29.2/protoc-29.2-linux-aarch_64.zip"
PROTOC_SHA256="29cf483e2fb21827e5fac4964e35eae472a238e28c762f02fb17dcd93ff8b89f"

# poryscript 3.6.1 (no arm64 release; built from source at this exact commit)
PORYSCRIPT_REPO="https://github.com/huderlem/poryscript"
PORYSCRIPT_TAG="3.6.1"
PORYSCRIPT_COMMIT="d9bc56bc84db479dc14c872a5b65e1e773fce69b"

# fetch_verified URL OUT [SHA256]: download, then require the given hash, or
# (Arm tarball) the hash Arm publishes next to it as URL.sha256asc.
fetch_verified() {
  local url="$1" out="$2" want="${3:-}" got
  curl -fsSL --retry 3 -o "$out" "$url" || { echo "[pins] ERROR: download failed: $url"; return 1; }
  if [ -z "$want" ]; then
    want="$(curl -fsSL --retry 3 "$url.sha256asc" | awk '{print $1}')" \
      || { echo "[pins] ERROR: no pinned hash and no $url.sha256asc"; return 1; }
  fi
  got="$(sha256sum "$out" | cut -d' ' -f1)"
  echo "[pins] $(basename "$out"): sha256 $got"
  [ -n "$want" ] && [ "$got" = "$want" ] || { echo "[pins] ERROR: sha256 mismatch for $url (want ${want:-?})"; return 1; }
}

# clone_poryscript DEST: shallow clone of the pinned tag, commit-checked
clone_poryscript() {
  local dest="$1"
  git -c advice.detachedHead=false clone -q --depth 1 --branch "$PORYSCRIPT_TAG" "$PORYSCRIPT_REPO" "$dest" || return 1
  [ "$(git -C "$dest" rev-parse HEAD)" = "$PORYSCRIPT_COMMIT" ] \
    || { echo "[pins] ERROR: poryscript $PORYSCRIPT_TAG is not commit $PORYSCRIPT_COMMIT"; return 1; }
}
