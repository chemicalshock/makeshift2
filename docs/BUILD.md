<!--
// -------------------------------------------------------------
//!\file BUILD.md
//!\brief Makeshift2 build configuration
//!\author Colin J.D. Stewart
// Copyright (c) 2026. Colin J.D. Stewart. All rights reserved
// -------------------------------------------------------------
-->

# Building C and C++ projects

Run `makeshift init` in the project root. Keep the generated bootstrap guard and put project settings before the line that includes `dep/makeshift2/makeshift.mk`.

## Single project

Place library sources under `src/lib/`, public headers under `src/inc/` and executable sources under `src/bin/`. Makeshift finds `.c` and `.cpp` files recursively. All executable sources and library sources link into one program, so provide one entry point. Files in `tst/` stay outside the build.

By default, `make` builds an executable when it finds executable sources, otherwise a static library when it finds library sources. With neither, it prepares dependencies only.

Set any of `BUILD_EXE`, `BUILD_STATIC` or `BUILD_SHARED` to select products explicitly. Use `1` to enable and `0` to disable. Unspecified products then default to disabled. For example, these settings build both library formats.

```makefile
PROJECT := mylib
BUILD_STATIC := 1
BUILD_SHARED := 1
```

| Command | Effect |
| --- | --- |
| `make -j4` | Prepare dependencies once and build enabled products in parallel |
| `make static`, `make shared`, `make exe` | Build only the corresponding enabled product and its inputs |
| `make MODE=release` | Build with `-O2 -DNDEBUG` in place of the debug default `-O0 -g` |
| `make TOOLCHAIN=clang VERBOSE=1` | Build with Clang and print full commands |
| `make clean` | Remove managed outputs for the selected packages, target, toolchain and mode |
| `make rebuild` | Clean first, then build all selected products |

## Packages

Register each package in the root makefile. For example, start with one format in `fracture-formats`.

```makefile
PROJECT := fracture-formats
PACKAGES := fmf
```

Give each package its own source layout under `packages/<name>/`. In `packages/fmf/makefile`, set the products to build.

```makefile
BUILD_STATIC := 1
BUILD_SHARED := 1
```

Run `make fmf` or `make PACKAGE=fmf` from the root, or `make -C ../.. fmf` from the package directory. The root includes package makefiles and prepares external dependencies once. Package product settings, source directories and flags inherit root defaults. Overrides stay local to the package. Command-line assignments take precedence.

List additional package names separated by spaces. Declare dependencies explicitly in the root makefile. For example, if a viewer uses the format library, write

```makefile
PACKAGES := fmf viewer
PACKAGE_viewer_REQUIRES := fmf
```

`make viewer` builds the required packages and skips unrelated ones. Includes such as `<fmf/format.hpp>` resolve to `packages/fmf/src/inc/format.hpp`. Executables and shared libraries link required libraries in dependency order, preferring static libraries when both formats exist. For shared-only dependencies, Linux and macOS builds use relative runtime paths. On Windows, make the required DLLs available on `PATH` or beside the executable.

## Configuration

- Set `SRC_DIR` and `INC_DIR` to change the defaults `src` and `$(SRC_DIR)/inc`. Use project-relative or package-relative paths. Use simple names without spaces or Make metacharacters. Set `EXCLUDE := src/lib/legacy/% src/bin/old.cpp` to exclude matching files using GNU Make patterns.
- Set `C_STANDARD` and `STANDARD` to change the C17 and C++20 defaults. Select `TOOLCHAIN=gcc` or `TOOLCHAIN=clang`. Override `CC`, `CXX` and `AR` as needed.
- Use `CPPFLAGS` for preprocessor options, `CFLAGS` and `CXXFLAGS` for language options, and `LDFLAGS` and `LDLIBS` for linking. `PUBLIC_LDLIBS` and `PUBLIC_CPPFLAGS` also apply to consuming packages.
- External dependency headers are available as `<alias/header.hpp>` and `<alias/package/header.hpp>` from the dependency's `src/inc/` and `packages/<package>/src/inc/` trees. Supply any external library link options explicitly.
- `TARGET_PLATFORM` (`linux`, `darwin`, `windows`) and `TARGET_ARCH` default to the host. They select layout and platform conventions. On x86 hosts,
  switching x86 widths adds `-m32` or `-m64` for native builds. Windows
  cross-builds select MinGW-w64 automatically. Other cross-builds require
  explicit tools, flags and libraries.

## Select the project targets

Set `TARGETS` before the Makeshift2 include in the root makefile. New
projects default to `TARGETS := native`. To build only Linux on a Linux host,
use the following setting.

```makefile
TARGETS := linux
```

For a project supporting Linux and Windows, set `TARGETS := linux windows`.
Plain `make` then builds both. Use `make TARGETS=linux` or
`make TARGET_PLATFORM=windows` to select one for a single invocation.
With one target, all the usual goals are available, including `make test`
on the host. The `linux` shorthand requires a Linux host and uses its
architecture.

## Build Windows products on Linux

Install the MinGW-w64 C and C++ compilers and binutils for the target.
On Debian or Ubuntu the 64-bit packages are `gcc-mingw-w64-x86-64` and
`g++-mingw-w64-x86-64`. Run these commands from the project root.

```sh
make -j4 TARGET_PLATFORM=windows TARGET_ARCH=x86_64
make -j4 TARGETS="native windows" MODE=release
make TARGETS="native windows" MODE=release package
make TARGETS="native windows" MODE=release clean
```

`native` selects the host platform and architecture. Its full name, such
as `linux-x86_64`, also works. `windows` means `windows-x86_64`. Use
`windows-i686` for 32-bit Windows with the i686 toolchain. Each profile
gets a separate Make invocation in the specified order. Parallel jobs
run within each profile. The release products on a typical Linux PC go
to `build/linux-x86_64/gcc/release/` and `build/windows-x86_64/gcc/release/`.

Use multiple targets with the default build, named packages, `exe`, `static`,
`shared`, `package`, `clean` or `rebuild`. Use a single profile for
installation and compilation databases. Run Windows tests on Windows.

Windows cross-builds default to the `x86_64-w64-mingw32-` or
`i686-w64-mingw32-` tool prefix. Set `CROSS_COMPILE` to change it, including
the trailing dash. Explicit `CC`, `CXX` and `AR` take precedence across
all profiles. Unset host-only overrides for mixed builds. Compilers must
report a matching Windows target with `-dumpmachine`.

Select target headers and libraries using `TARGET_PLATFORM` and
`TARGET_ARCH` in package makefiles. Build code generators with a host
compiler. Supply Windows builds of any programs shipped with the product.

## Output layout

Only executables and libraries go under `BUILD_DIR/<platform>-<arch>/<toolchain>/<mode>/<project-or-package>/`.
The default product directory is `build/`. Each package keeps its intermediate files in
`packages/<name>/src/bld/<platform>-<arch>/<toolchain>/<mode>/`. A project without packages uses
`src/bld/<platform>-<arch>/<toolchain>/<mode>/.work/<project>/`. Changing `SRC_DIR` moves `bld/` with the
sources. A custom `BUILD_DIR` adds
`.outputs/<BUILD_DIR>/` before the work profile so separate builds cannot reuse stale commands.

For example, building and testing a package named `fmf` produces this layout.

```text
build/linux-x86_64/gcc/debug/fmf/
├── bin/fmf
└── lib/
    ├── libfmf.a
    └── libfmf.so
packages/fmf/src/bld/linux-x86_64/gcc/debug/
├── obj/
├── pic/
├── headers/
└── tests/
build/deps/
├── links.state
└── resolved.paths
```

Makeshift leaves the repository's root `bld/` directory alone. Before upgrading
an older project, clean existing profiles with the previous version. Keep its
work directories until cleanup because they record ownership of published files.
If an older checkout has ownership records in `bld/deps/` or `bld/install/`,
move those directories to `build/deps/` and `build/install/` respectively
before using the new version. If the destination already exists, compare the
records first and preserve both copies until you have reconciled them.
Add `/src/bld/` and `/packages/*/src/bld/` to existing projects' ignore rules.

Executables go in `bin/` alongside `lib/`. Object paths preserve source subdirectories. Shared libraries use separate position-independent objects. Compiler dependency files track headers, and Makeshift records compile and link commands so changes to flags or source lists trigger the affected work. Static archives are recreated when inputs change to drop removed members.

Use `make clean PACKAGE=fmf MODE=release` to remove just that package's release output for the current toolchain and target. Dependency links, caches and other profiles remain intact.

## Tests and editor support

```sh
make -j4 test
make test PACKAGE=fmf
make compdb
make test compdb PACKAGE=fmf
```

Each `.c` or `.cpp` under `tst/` becomes a separate executable in the unit's `tests/bin/` work tree with a `.test` suffix before any platform extension. It links the unit's library objects and required package libraries. Give each source a main function, or use a framework that supplies one. With Shocktest declared in `.deps`, include `<shocktest/shocktest.hpp>`. Tests run from the project root. Missing tests, compilation errors and nonzero test exits fail the target.

Set `TEST_DIR` to change the source directory. Use `TEST_EXCLUDE` for unit-relative Make patterns such as `tst/helpers/%`, `TEST_CPPFLAGS` for test compilation, `TEST_LDLIBS` for test linking and `TEST_ARGS` for runtime arguments.

### System tests

Place one executable at `tst/sy/runner` in the project or package. With a custom `TEST_DIR`, use
`$(TEST_DIR)/sy/runner`. On Windows, Makeshift also looks for `runner.exe`. The runner can be
a compiled program or a script with a shebang. For example, save this as `tst/sy/runner` for
a CLI project that supports `--help` and has Python 3 available.

```python
#!/usr/bin/env python3
import os
import subprocess

subprocess.run([os.environ["MAKESHIFT_TEST_EXE"], "--help"], check=True)
```

On POSIX systems run `chmod +x tst/sy/runner` from the directory containing `tst/`.
For shell scripts use `#!/bin/sh`. The runner chooses which helpers to invoke.

Run `make test` from the project root. Makeshift builds the selected unit's enabled products
before starting its runner from the project root. It passes `TEST_ARGS` and sets
`MAKESHIFT_TEST_EXE` to the absolute path of that unit's executable, or an empty string
for a library-only unit. A system suite can run on its own or alongside C and C++ tests.
A non-executable runner or a nonzero exit fails the target. `TEST_EXCLUDE` applies to the runner too.

### Compilation database

`make compdb` writes `compile_commands.json` in the root without compiling products. It includes the selected units and their requirements. Run it alongside `test` for test commands. Regenerate after changing flags, packages or source files. The database includes working directories and compiler arguments, so keep it out of Git.

## Build hooks

Define trusted shell commands in the root makefile before the framework include.

```makefile
PRE_BUILD := sh scripts/generate-headers.sh
POST_BUILD := sh scripts/check-products.sh
```

The pre-build command runs once before preparing active compiler inputs, including for `test` and `compdb`. Make discovers source paths before this command runs. The post-build command runs after the default `all` target's products succeed, including during `install`, `package` and `rebuild`. Use `make PACKAGE=fmf` for both hooks on a selected package. A failing command stops its target. Dependency resolution never invokes these hooks.

## Staging and distribution

```sh
make install MODE=release DESTDIR="$PWD/stage" PREFIX=/usr
make uninstall DESTDIR="$PWD/stage" PREFIX=/usr
make package MODE=release VERSION=1.2.0
```

`PREFIX` defaults to `/usr/local`. `DESTDIR` adds a staging directory before the absolute prefix. Set both explicitly when testing. The installer copies enabled executables to `bin/`, libraries to `lib/` and public headers to `include/<unit>/`. Use `INSTALL_HEADERS=0` to omit headers. With `PACKAGE`, only selected units are installed. Include any required shared libraries in the selection, for example `PACKAGE="viewer fmf"`.

Ownership records under `build/install/` survive `make clean`. Keep them until you uninstall. Use the same
project, selection, prefix and staging directory for uninstall. Unmanaged collisions, linked paths and
modified installed files stop the operation. Empty directories remain in place. A subsequent install
reconciles that unit's file list with its current enabled products.

`make package` creates a gzip-compressed tar archive under the `BUILD_DIR/<profile>/.dist/` directory, with
optional version and package names in the filename. The archive contains the same relative `bin/`, `lib/` and
`include/` layout and requires `tar`. A full clean of that profile removes its archives. No system
installation is needed.
