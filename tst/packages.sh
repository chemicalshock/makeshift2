#!/bin/sh
# --------------------------------------------------------------------
# !\file tst/packages.sh
# !\brief Exercise package selection, library interfaces and graph validation.
# Copyright (c) 2026. Colin J.D. Stewart. All rights reserved
# --------------------------------------------------------------------
set -eu
project=$(CDPATH= cd -P "$(dirname "$0")/.." && pwd -P)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export HOME=$tmp TMPDIR=$tmp MAKESHIFT_HOME=$tmp/.makeshift PATH="$tmp/.makeshift/bin:$PATH"
export GIT_ALLOW_PROTOCOL=''
sh "$project/install.sh" </dev/null > "$tmp/log"
case "$(uname -s)" in
    Linux) platform=linux; ext=so ;;
    Darwin) platform=darwin; ext=dylib ;;
    *) exit 77 ;;
esac
mkdir "$tmp/format-test"
cd "$tmp/format-test"
makeshift init --yes > "$tmp/log"
cat > settings <<'MAKE'
PACKAGES := app fmf io base unrelated
PACKAGE_app_REQUIRES := fmf io
PACKAGE_fmf_REQUIRES := base
PACKAGE_io_REQUIRES := base
CPPFLAGS := -DROOT=3
MAKE
cat makefile >> settings
mv settings makefile
for u in app fmf io base unrelated; do
    mkdir -p "packages/$u/src/inc" "packages/$u/src/lib"
    printf 'BUILD_STATIC := 1\n' > "packages/$u/makefile"
done
printf 'BUILD_EXE := 1\n' > packages/app/makefile
printf 'BUILD_SHARED := 1\nCPPFLAGS += -DPRIVATE=2\nPUBLIC_CPPFLAGS := -DFORMAT_API=1\n' > packages/fmf/makefile
echo 'int base();' > packages/base/src/inc/base.hpp
echo 'int shared_data = ROOT; int base(){return shared_data;}' > packages/base/src/lib/common.cpp
echo 'int read_format();' > packages/fmf/src/inc/format.hpp
echo '#include <base/base.hpp>
int read_format(){return base()+PRIVATE;}' > packages/fmf/src/lib/common.cpp
echo 'int read_io();' > packages/io/src/inc/io.hpp
echo '#include <base.hpp>
int read_io(){return base();}' > packages/io/src/lib/common.cpp
mkdir -p packages/app/src/bin
echo '#include <fmf/format.hpp>
#include <io/io.hpp>
#ifndef FORMAT_API
#error missing public package flag
#endif
#ifdef PRIVATE
#error private package flags leaked
#endif
int main(){return read_format()+read_io()-8;}' > packages/app/src/bin/main.cpp
echo '#error unrelated package should not be compiled' > packages/unrelated/src/lib/bad.cpp
target=$platform-$(uname -m)
outputs=build/$target/gcc/debug
# Unrelated records in the old location must not affect dependency resolution.
mkdir -p bld/deps
echo unrelated > bld/deps/links.state
echo private > bld/deps/resolved.paths
make -j4 app
[ -s build/deps/links.state ]
[ -s build/deps/resolved.paths ]
grep -qx unrelated bld/deps/links.state
grep -qx private bld/deps/resolved.paths
work=packages/app/src/bld/$target/gcc/debug
[ -s "$work/obj/bin/main.cpp.o" ]
[ -s "$work/obj/bin/main.cpp.o.d" ]
[ -s "$work/.exe.inputs" ]
[ -d "$work/headers/internal" ]
[ -s "packages/fmf/src/bld/$target/gcc/debug/pic/lib/common.cpp.o" ]
[ -s "packages/base/src/bld/$target/gcc/debug/.static.inputs" ]
[ "$(find "$outputs" -type f | wc -l)" -eq 4 ]
[ ! -d "$outputs/unrelated" ]
[ -f "$outputs/base/lib/libbase.a" ]
[ -f "$outputs/fmf/lib/libfmf.$ext" ]
[ -f "$outputs/io/lib/libio.a" ]
app=$PWD/$outputs/app/bin/app
(cd "$tmp" && "$app")
make -j4 PACKAGE=app VERBOSE=1 > "$tmp/log"
if grep -Eq ' -c | -o | rcs ' "$tmp/log"; then cat "$tmp/log"; exit 1; fi
make -j4 PACKAGE=fmf MODE=release
[ ! -d "build/$target/gcc/release/app" ]
[ ! -d "build/$target/gcc/release/io" ]
if make app PACKAGE_base_REQUIRES=app > "$tmp/log" 2>&1; then exit 1; fi
grep -q 'app fmf base app' "$tmp/log"
if make app PACKAGE_base_REQUIRES=missing > "$tmp/log" 2>&1; then exit 1; fi
grep -q 'app fmf base missing' "$tmp/log"
mkdir -p packages/app/tst/ut
cp packages/app/src/bin/main.cpp packages/app/tst/ut/test.cpp
mkdir -p packages/app/tst/sy packages/base/tst/sy
cat > packages/app/tst/sy/runner <<'RUNNER'
#!/bin/sh
set -eu
"$MAKESHIFT_TEST_EXE"
echo app >> app.log
RUNNER
cat > packages/base/tst/sy/runner <<'RUNNER'
#!/bin/sh
set -eu
test -z "$MAKESHIFT_TEST_EXE"
echo base >> base.log
RUNNER
chmod +x packages/app/tst/sy/runner packages/base/tst/sy/runner
make -j4 test PACKAGE='app base'
printf 'app\n' | cmp - app.log
printf 'base\n' | cmp - base.log
make -j4 app test compdb
printf 'app\napp\n' | cmp - app.log
printf 'base\n' | cmp - base.log
[ -s "$work/tests/obj/ut/test.cpp.o.json" ]
[ -x "$work/tests/bin/ut/test.cpp.test" ]
grep -q "$work/tests/obj/ut/test.cpp.o" compile_commands.json
grep -q 'packages/app/tst/ut/test.cpp' compile_commands.json
if grep -q unrelated compile_commands.json; then exit 1; fi
make -j4 PACKAGE='app io base fmf' install DESTDIR="$tmp/stage" PREFIX=/usr
make clean PACKAGE=fmf
[ ! -d "packages/fmf/src/bld/$target/gcc/debug" ]
[ -d "packages/fmf/src/bld/$target/gcc/release" ]
[ -d "$work" ]
"$tmp/stage/usr/bin/app"
make PACKAGE='app io base fmf' uninstall DESTDIR="$tmp/stage" PREFIX=/usr
make clean PACKAGE=app
[ ! -e "$app" ]
[ ! -d "$work" ]
[ ! -d "$outputs/fmf" ]
[ -d "$outputs/base" ]
[ -d dep/makeshift2 ]
printf 'Package build tests passed.\n'
