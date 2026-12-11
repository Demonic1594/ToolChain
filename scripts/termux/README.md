# Termux native-build bridge

The and-code environment runs behind PRoot, where the native aarch64
compiler cannot exec (see [NATIVE-GCC-STATUS.md](../../NATIVE-GCC-STATUS.md)).
Termux runs natively on the same kernel - and both share the device's
loopback network. This bridge lets and-code drive native builds inside
Termux over `127.0.0.1` and get byte-identical ROMs in ~2-3 minutes
(lane proven identical by the `native-arm64` CI job).

```
[and-code PRoot]  curl 127.0.0.1:8042 (token)  ->  [Termux bridge-server.py]
        ^                                                    |
        +---------------- ROM via GET /file <----------------+   ER_ARM_TC=native build
```

## One-time setup (in Termux, ~15 min incl. downloads)

```bash
# Termux from F-Droid, storage permission granted, then:
pkg install -y git python
git clone https://github.com/Demonic1594/ToolChain.git ~/ToolChain
bash ~/ToolChain/scripts/termux/setup-native-lane.sh
```

The setup script installs everything (Arm's aarch64-hosted GCC 13.2.rel1,
the glibc runtime it needs on bionic, patchelf, arm64 protoc, poryscript
from source, native host tools) and runs a compile smoke test. Every
download is pinned and hash-checked in `scripts/native-lane-pins.sh`.

## Start the bridge (keep Termux alive)

```bash
termux-wake-lock                      # optional: avoid Android killing it
python ~/ToolChain/scripts/termux/bridge-server.py
```

On first start the server creates a random token in
`~/.config/toolchain-bridge/token` (Termux home, mode 600) and prints the
pairing command. Restarts reuse the same token.

## Pair and drive it from and-code

```bash
bash scripts/termux/termux-client.sh pair <token>     # once, with the printed token
bash scripts/termux/termux-client.sh health
bash scripts/termux/termux-client.sh build            # build main + fetch the ROM
bash scripts/termux/termux-client.sh build my-branch  # or any pushed branch/tag
bash scripts/termux/termux-client.sh run 'uname -m'   # any command in the workspace
bash scripts/termux/termux-client.sh put local.c rel/path.c
bash scripts/termux/termux-client.sh get rel/path out
```

`pair` stores the token in `~/.config/toolchain-bridge/token` on the
and-code side (mode 600). `build` checks out the ref (default `main`),
builds at `-j4` with `ER_ARM_TC=native`, stops if any step fails, and saves
the ROM to `/sdcard/GameBoy/Pokemon - Elite Redux (v2.65.2.3b).gba`.

## Security model (deliberately narrow)

- Listens on `127.0.0.1` only - unreachable from other devices
- Every request needs the token (constant-time compared). It is never
  written to shared storage: any app with storage permission could read
  `/sdcard` and then use `/run`. Older versions kept it in
  `/sdcard/ToolChain-bridge/token`; delete that file and pair again.
- File endpoints are confined to the Termux workspace; `/run` executes
  with Termux user rights - treat the token like a local password
- One job at a time (409 `busy` otherwise)

## Notes

- Uncommitted local changes do NOT ride along - commit and push first
  (or `put` individual files into the Termux workspace).
- The build uses Termux clang for the host tools (preproc, gbagfx, ...)
  and Arm's GCC 13.2.rel1 for the game itself; target-side newlib/libgcc
  come from the bundled toolchain (no armv4t multilib in Arm's release).
- Boot testing stays on the and-code/CI side; the lane's ROM is
  byte-identical to the verified x86_64 build by construction.
