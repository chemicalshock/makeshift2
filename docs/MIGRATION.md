# Migrating a Makeshift v1 project

Migrate one repository on a branch. Keep v1 installed while you compare its outputs and tests with v2. The two frameworks use separate repositories.

1. Record your working v1 build commands, compiler flags, exported headers, library names and test results. Check for tracked dependency links with `git ls-files -s dep` (mode `120000`).
2. [Install Makeshift2](INSTALL.md) and run `makeshift init` in the project root. It preserves existing makefiles. Keep their custom settings and replace the old framework include with the v2 include shown below. To get a generated bootstrap guard, initialise an empty scratch directory and copy the guard into the project makefile.
3. Declare dependencies with `makeshift +dep name --path ../name`. It can detect Git origins. Use `--local` for directories that must stay path-only. Supply those directories on every build machine.
4. Run `makeshift deps list`, `makeshift deps` and `makeshift deps check`. Review destinations before retiring old links. An existing correct unmanaged link stays unmanaged. Once the new mapping works, remove only the old link entries from Git using `git rm --cached -- dep/name`. Leave source checkouts in place.
5. Review and commit `.deps`, `.deps.lock` for Git dependencies, the makefiles and ignore rules. Ignore
   `dep/`, `build/`, `src/bld/`, `packages/*/src/bld/`, `.deps.local`, `compile_commands.json` and any custom
   output directory. Review the [vendored bootstrap procedure](INSTALL.md#build-without-an-installed-command)
   for clean CI machines.
6. Compare debug and release products, run `make test` and test a clean clone with `make DEPS_FROZEN=1`. Only add `DEPS_ALLOW_LOCAL=1` when you supply all path-only dependencies externally.

## Common changes

| Makeshift v1 | Makeshift2 |
| --- | --- |
| `include dep/makeshift/makeshift.mk` | `include dep/makeshift2/makeshift.mk` |
| `makefile.project.mk` | Explicitly include project settings before the framework include |
| `OUT_DIR` and `bld/` | Products default to `build/`. Temporary objects go under each unit’s `src/bld/`. |
| `CXX_STD` | `STANDARD` defaults to `c++20`. Set `STANDARD := c++17` for an older project. |
| `USER_CPPFLAGS`, `USER_CXXFLAGS`, `USER_LDFLAGS` | `CPPFLAGS`, `CXXFLAGS`, `LDFLAGS` |
| `MODE`, `VERBOSE`, `BUILD_EXE`, `BUILD_STATIC`, `BUILD_SHARED` | Keep these settings and check which products are enabled |
| Package directory paths | Register names in `PACKAGES` and use `packages/<name>/makefile` |
| Unit test sub-makefiles | `make test` builds one program per test source. Set `TEST_DIR := src/tst/ut` for a legacy tree. |
| Unqualified external headers | Include `<alias/file.hpp>` or `<alias/package/file.hpp>` |

V2 discovers C and C++ sources under `src/lib/` and `src/bin/`. Port custom assembly rules, generated sources and system-test runners explicitly. See the [build guide](BUILD.md) for product settings and hooks.

## Verification matrix

Run `sh tst/run.sh` from the framework checkout. Integration tests use temporary projects and local Git repositories. The GitHub Actions workflow runs the POSIX suites on Ubuntu and macOS with modern GNU Make, plus configuration and junction/build smoke tests on Windows with MSYS2 UCRT64 and MinGW GCC. WSL follows the Linux path. macOS and native Windows results require those runners.

The Linux development host used GNU Make 4.4.1 and Git 2.47.3. Use GNU Make 4.x, Git, a POSIX shell and common shell utilities. GCC and Clang use GNU-style command lines. On macOS select GNU Make as `make` or invoke `gmake`. Native MSVC, recursive dependency manifests, automatic cache eviction and package version solving are outside this release.
