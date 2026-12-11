# EliteRedux ToolChain — modular build pipeline

Self-contained build system for the patched **Pokémon Elite Redux** source
(v2.65.2.3b, `upcoming` branch): toolchain, codegen tooling, emulator test
harness, and a stage runner that takes you from archive to boot-tested GBA
ROM with one command.

> **Current release: `v1.1.0`** — batched deterministic codegen, native-JDK
> lane, per-push CI with ROM artifacts, and a toolchain-only `main` branch.
> Game-source work continues on `eliteredux-source` (fixes 3-164 on `eliteredux-source`, SabreVoir).

Runs **natively on x86-64** (any Linux sandbox, CI runner, or PC) and
**transparently under qemu emulation on aarch64** (e.g. an Android phone in
a PRoot/Alpine environment) with the exact same verified GCC 13.2 toolchain
(Ubuntu's `gcc-arm-none-eabi 15:13.2.rel1-2` build) — no compiler-version
drift between machines. On aarch64 there is also a faster **native lane**
(`ER_ARM_TC=native`, Arm's aarch64-hosted 13.2.rel1) that CI proves
byte-identical to the x86-64 build; see [Native aarch64 lane](#native-aarch64-lane).

## Quick start

```bash
./run.sh                # full pipeline: extract -> prep -> env -> build -> verify
```

That is all. First run without a local archive downloads the toolchain
archive (SHA256-verified before extraction): the slim ~300 MB `toolchain-v2`
release when it exists, otherwise the ~447 MB `toolchain-v1` release. The ROM lands
in `modules/06-eliteredux-source/pokeemerald_modern.gba` and stage 6
boot-tests it in the bundled scriptable mGBA (2500 frames, failing on a
crash or a blank screen) and prints the ROM's sha256.

One-time prerequisites by host arch:

| Host | Setup |
|---|---|
| x86_64 | `apt install build-essential libpng-dev` plus the ffmpeg 6.1 runtime libs (`libavcodec60 libavfilter9 libavformat60 libavutil58 libswresample4 libswscale7 libpostproc57` — names from Ubuntu 24.04/noble; needed by the bundled mGBA harness). Stages 0-3 then run natively. |
| aarch64 | `apk add qemu-x86_64 make perl zstd openjdk17` (or distro equivalent; a native JDK ≥17 makes codegen ~60x faster — see [docs/README-CODEGEN.md](docs/README-CODEGEN.md)), then `./scripts/fetch-x86_64-root.sh` once (needs network, ~250 MB). Stage 2 auto-detects the arch and wraps every x86-64 binary in a qemu shim. |

## Stages

`./run.sh` executes these in order; each stage is also a standalone script
in `scripts/` and can be re-run or resumed individually.

| # | Stage | What it does |
|---|---|---|
| 0 | `00-extract` | Resolve the toolchain archive (local zip → local v1 parts → auto-download from `toolchain-v2`, falling back to `toolchain-v1`; v1 or v2 hash, always SHA256-verified), extract into `modules/` |
| 1 | `01-restore-exec-bits` | `chmod +x` every ELF/script/binary, touch prebuilt host tools |
| 2 | `01b-wrap-x86_64` | *aarch64 only:* rename each x86-64 binary to `*.x86_64` and leave a qemu-launching shim at its original path |
| 3 | `01c-apply-patches` | Copy the `patches/eliteredux-source/` overlay (source-level fixes, e.g. the codegen batching/determinism work) into `modules/06-eliteredux-source/` |
| 4 | `02-env` | Build the unified `devkitARM/` bin dir (symlink shim incl. bare `as`/`ld`), export `PATH`/`CPATH`/`CPLUS_INCLUDE_PATH` (+ native-JDK codegen path on aarch64), verify the toolchain |
| 5 | `03-build` | Detached (`setsid nohup`) `make -j$N` with `MAKE_EXIT=` recorded in `logs/build.log`; cleans 0-byte `.o` first, waits and reports. `N` = `ER_BUILD_JOBS`, else `nproc` on x86-64 and the native lane, else 3. A lock (`logs/.build.lock`) refuses a second concurrent build, and a failing `02-env` stops the build instead of compiling with a broken environment |
| 6 | `04-verify` | Data-pipeline assertions (generated ability data, ROM size, `.map`), ROM sha256 (`logs/rom.sha256`), 2500-frame mGBA boot test via `scripts/boottest.py` that fails if the final frame is blank (fewer than 4 colors); frames saved to `logs/boot/` |

Runner options:

```
./run.sh --from 4       # resume at a stage (number or name: --from build)
./run.sh --only env     # run a single stage
./run.sh --force        # re-extract; existing modules/ moved to modules/.backup/
./run.sh --list         # list stages
```

Standalone helpers:

```bash
bash scripts/selftest.sh            # smoke-test every toolchain component (~1 min)
bash scripts/check-compile.sh FILE… # compile-check game sources (exact Makefile flags, -Werror)
"$MOD_PY/bin/python3.11" scripts/boottest.py ROM [OUTDIR] [FRAMES]
                                    # boot test with screenshots (OUTDIR/boot_f*.bmp)
bash scripts/repack-archive.sh      # build the slim v2 archive from the v1 zip (maintainers)
```

Useful after editing game source (incremental build, then boot test):

```bash
./run.sh --from 4
tail -f logs/build.log          # watch progress; grep MAKE_EXIT for completion
```

## Build-time expectations

| Scenario | x86_64 | aarch64 (this pipeline) |
|---|---|---|
| Full rebuild (fresh `build/`) | **~2.5 min** at `-j4` (whole CI job ~4 min) | **~20 min** at `-j3` with native-JDK codegen (~30 under phone load); native lane is much faster |
| Codegen phase alone | <30 s | **~4 s** batched, native JVM (~13-30 s if only the qemu JVM is available) |
| Incremental C edit | seconds-minutes | ~1-2 min for a handful of files |

aarch64 notes: guest `/proc` load reflects the Android host, so a busy phone
throttles the emulated compiler. `-j3` deliberately leaves headroom; `-j1`
is the conservative fallback (~70 min full rebuild) and is always safe since
builds are incremental.

## Repository layout

```
run.sh                  stage runner
archives/               SHA256SUMS (v2 and v1 joined archives + v1 parts).
                        The archive is a GitHub Release asset: slim v2
                        (~300 MB, `toolchain-v2`, made by the manual
                        "publish slim archive" workflow) or v1 (~447 MB,
                        `toolchain-v1`). Stage 0 downloads it on first run
                        (override with TOOLCHAIN_ARCHIVE_URL) or uses a
                        local zip / parts. THIRD_PARTY_NOTICES.md lists
                        what it bundles
patches/                source-level overlays copied over modules/ by stage
                        01c (currently: tools/codegen batching + fixes)
scripts/                one stage per script + fetch-x86_64-root.sh,
                        selftest.sh (toolchain smoke test), check-compile.sh,
                        boottest.py (boot test with screenshots),
                        repack-archive.sh, native-lane-pins.sh (pinned,
                        hash-checked native-lane downloads), termux/
.github/workflows/      CI: lint (shellcheck, Python syntax), full pipeline
                        (selftest -> build -> boot test) on ubuntu-24.04 with
                        the archive cached, and the native arm64 byte-compare;
                        docs-only pushes are skipped. ROM + boot frames are
                        attached as artifacts
docs/                   the package guides: SETUP, CODEGEN, PROJECT — path
                        mapping notes at the top of each file
modules/                (extracted, gitignored) versioned components:
  01-binutils           ARM assembler/linker (matches the gcc)
  02-gcc                arm-none-eabi GCC 13.2 (the "modern" build — required;
                        agbcc cannot parse this source)
  03-jdk / 04-kotlinc   Java/Kotlin toolchain for the proto codegen pipeline
  05-python-mgba        scriptable mGBA emulator harness + libmgba
  06-eliteredux-source  the game source — edit here
  07-tools-notes        upstream test scripts, cheat harnesses, check-compile
  08-agbcc              legacy compiler, unused (v1 archive only)
  09-reference-roms     older reference build (v1 archive only)
```

`modules/` is fully regenerable from `archives/`, which is why it is not
committed. Everything the toolchain produces (ROM, `.elf`, `.map`, `build/`
object cache) lives under `modules/06-eliteredux-source/`.

**Source changes travel on the `eliteredux-source` branch**: `modules/` is
gitignored, so modified/new game-source files are force-tracked there at
their real paths. Overlay onto a fresh extraction with
`git checkout eliteredux-source -- modules/06-eliteredux-source/`.

## How the aarch64 (qemu) mode works

The bundled toolchain is x86-64 ELF. On an aarch64 host stage 2:

1. Renames every x86-64 executable to `<name>.x86_64`.
2. Writes a tiny `#!/bin/sh` shim at the original path that exports
   `QEMU_LD_PREFIX`/`LD_LIBRARY_PATH` (pointing at a Debian trixie glibc
   sysroot in `modules/90-x86_64-root`) and `exec`s
   `qemu-x86_64 -L <sysroot> <name>.x86_64`.

Because the shim sits at the original path, *every* invocation style works —
PATH lookup, GCC's internal `cc1`/`collect2` execs, even this Makefile's
`$(shell PATH=<broken> gcc --print-prog-name=cc1)` trick (the shims are
deliberately PATH-independent). `scripts/fetch-x86_64-root.sh` builds the
sysroot: Debian trixie base with dependency closure, plus the Ubuntu noble
ffmpeg 6.1 libraries the mGBA harness needs. Every `.deb` is checked against
the SHA256 in the signed-repo `Packages` index before it is unpacked, and all
downloads use HTTPS.

**Codegen does not pay the qemu tax**: `scripts/02-env.sh` prefers a native
JDK (≥17) when one actually starts, and the codegen jars are class-version
61 so any JVM ≥ 17 runs them (generators: ~21 s each under qemu vs <1 s
native). Details, limits, and failure modes: [docs/README-CODEGEN.md](docs/README-CODEGEN.md).

Verified end-to-end on aarch64/PRoot: full build `MAKE_EXIT=0` in ~20 min
with `make -j3` + native-JDK codegen. Without a usable native JDK the
codegen phase alone adds ~15-20 min of qemu-executed JVM time. Older
all-qemu `-j1` builds took ~70 min.

## Editing and building elsewhere

Two supported workflows:

- **Edit + build locally** — change files under `modules/06-eliteredux-source/`,
  then `./run.sh --from 4`.
- **Edit here, build remotely** — the repo is self-describing: push your
  commits, then on any x86-64 Linux box (sandbox, CI, a PC) clone,
  `./run.sh`, done. Stage 2 is a no-op there; everything runs natively.
  Or skip the box entirely: CI (`.github/workflows/`) runs the full pipeline
  on every push and attaches the ROM as an artifact.

## Integrity and verification

- `archives/SHA256SUMS` covers the v2 archive, the v1 archive and every v1
  part; stage 0 refuses to extract on mismatch. `scripts/repack-archive.sh`
  rebuilds v2 from v1 byte-for-byte, so the v2 hash can be checked by anyone.
- Stage 6 is a real boot test (mGBA runs 2500 frames; a crash or a blank
  final frame fails the pipeline) and records the ROM sha256 in
  `logs/rom.sha256` and, in CI, the job summary. It is not a gameplay
  playtest — see `docs/project/` for what remains untested.
- The native-lane downloads (Arm toolchain, protoc, poryscript) are pinned
  and hash-checked in `scripts/native-lane-pins.sh`.

## Known quirks

- On aarch64, host processes that inherit the exported `LD_LIBRARY_PATH`
  may print musl `Error relocating ... libz.so.1` noise — harmless for the
  qemu consumers (they fall back correctly) and neutralized for native
  consumers by the `/usr/lib` prefix that `02-env.sh` adds in native-JDK
  mode.
- `flips-linux` links GTK 3, which the sysroot intentionally omits; it is not
  used by the build. Apply `.bps` patches with flips on a desktop if needed.
- Fresh builds no longer differ from each other: the codegen overlay fixes
  the protobuf-hash-based party symbol names that made `trainers.h` (and
  linker section order) vary per JVM, which is what produced the old
  "differs by a few bytes" notes. Header regeneration is deterministic, and
  the 57 per-file JVM spawns are one batched run (~4 s native / ~13-30 s
  under qemu, from ~330 s).

## Native aarch64 lane

`ER_ARM_TC=native` swaps the qemu-wrapped x86-64 GCC for Arm's
aarch64-hosted arm-none-eabi 13.2.rel1 (`modules/10-native-gcc/`), so an
aarch64 host compiles without emulation. The `native-arm64` CI job builds
this way on a GitHub arm64 runner and fails if the ROM is not byte-identical
to the x86-64 build. Status and history: [NATIVE-GCC-STATUS.md](NATIVE-GCC-STATUS.md).

On Android, `scripts/termux/` sets the lane up in Termux and runs a small
token-protected HTTP bridge so a PRoot session can trigger builds there; see
[scripts/termux/README.md](scripts/termux/README.md). The bridge token is
kept in `~/.config/toolchain-bridge/token` (mode 600), never on shared
storage.

## Documentation

- `docs/README.md` — documentation index + reading order
- `THIRD_PARTY_NOTICES.md` — bundled components, their licenses and sources
- `docs/README-SETUP.md` — deep dive: extraction format, environment,
  toolchain fixes, every build gotcha that actually happened, packaging notes
- `docs/README-CODEGEN.md` — the textproto → C pipeline: edit rules, string
  length limits, jar targets, failure modes and recovery
- `docs/project/` — the game-side docs, split by topic:
  `fixes.md` (source fixes 3-33 from the original package; the current
  list lives with the source on the `eliteredux-source` branch),
  `game-changes.md` (Shedinja, SabreVoir, custom abilities, learnsets),
  `cheats.md` (emulator-verified cheat codes),
  `testing.md` (mGBA harness usage, struct-offset derivation),
  `open-findings.md` (open items + playtest priorities)
