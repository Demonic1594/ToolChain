# Third-party notices

The release archive (`pkmn-ER-toolchain.zip`) bundles prebuilt third-party
software so the build runs without network installs. None of it was written
for this repository. Each component keeps its own license; this file says
what is bundled, under which license, and where its source lives.

The scripts in this repository are separate from these components. This
repository does not yet carry its own license file.

| Archive folder | Component | Version | License | Source |
|---|---|---|---|---|
| `gcc-arm-none-eabi/` | GCC cross compiler (Ubuntu package `gcc-arm-none-eabi`) | 13.2.rel1 (Ubuntu `15:13.2.rel1-2`) | GPL-3.0-or-later, runtime libraries under the GCC Runtime Library Exception 3.1 | Ubuntu source package `gcc-arm-none-eabi` |
| `gcc-arm-none-eabi/` | newlib C library (Ubuntu `libnewlib-arm-none-eabi`, `libnewlib-dev`) | 4.4.0.20231231-2 | BSD-style and other permissive licenses, see the bundled `copyright` file | Ubuntu source package `newlib` |
| `gcc-arm-none-eabi/` | libstdc++ for arm-none-eabi (Ubuntu `libstdc++-arm-none-eabi-*`) | matches GCC | GPL-3.0-or-later with the GCC Runtime Library Exception 3.1 | Ubuntu source package `libstdc++-arm-none-eabi` |
| `binutils-arm-none-eabi/` | GNU binutils (Ubuntu `binutils-arm-none-eabi`) | 2.42 (Ubuntu `23`) | GPL-3.0-or-later | Ubuntu source package `binutils-arm-none-eabi` |
| `jdk-21/` | OpenJDK runtime and compiler (Ubuntu build) | 21.0.12+8 | GPL-2.0 with the Classpath Exception; per-module notices in `jdk-21/legal/` | Ubuntu source package `openjdk-21` |
| `kotlinc/` | Kotlin compiler | 2.0.10 | Apache-2.0; see `kotlinc/license/` | https://github.com/JetBrains/kotlin |
| `python3.11-mgba/` | CPython | 3.11.16 | PSF License Version 2 | https://www.python.org/downloads/source/ |
| `python3.11-mgba/` | mGBA Python bindings | 0.10.2 | MPL-2.0 | https://github.com/mgba-emu/mgba |
| `python3.11-mgba/` | cffi, pip, setuptools, cached-property | as bundled | MIT / BSD; license files in each `*.dist-info/` | PyPI |
| `mgba-libs/` | libmgba | 0.10 | MPL-2.0 | https://github.com/mgba-emu/mgba |
| `mgba-libs/` | libzip | 4 (soname) | BSD-3-Clause | https://libzip.org/ |
| `mgba-libs/` | inih | 1 (soname) | BSD-3-Clause | https://github.com/benhoyt/inih |
| `eliteredux-source/` | Elite Redux game source, a fan project built on the pret pokeemerald decompilation | v2.65.2.3b | See the project's own files; in-tree tools under `tools/*/LICENSE` | Elite Redux and https://github.com/pret/pokeemerald |

The Ubuntu packages ship their full copyright and license text inside the
archive, under `*/share/doc/<package>/copyright`. Their exact source code is
available from Ubuntu for the versions listed above (for example with
`apt-get source <package>` on Ubuntu 24.04).

The GNU toolchain components are distributed unmodified, as Ubuntu built
them. Pokémon is a trademark of Nintendo, Creatures Inc. and GAME FREAK inc.
This project is not affiliated with or endorsed by them. Starting with the
`toolchain-v2` archive, no prebuilt game ROM is included; the build makes
the ROM from source.
