#!/bin/sh
# --------------------------------------------------------------------
# !\file tst/build.sh
# !\brief Exercise the installed build engine with disposable C/C++ projects.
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
    *) printf 'This test needs a POSIX compiler environment.\n'; exit 77 ;;
esac
target=$platform-$(uname -m)
build() {
    make -j4 VERBOSE=1 "$@" > "$tmp/log" 2>&1 || { cat "$tmp/log"; exit 1; }
}
reject() {
    if make "$@" > "$tmp/error" 2>&1; then cat "$tmp/error"; exit 1; fi
}
noop() {
    build "$@"
    if grep -Eq ' -c | -o | rcs ' "$tmp/log"; then cat "$tmp/log"; exit 1; fi
}
cd "$tmp"
mkdir -p 'local lib/src/inc' 'local lib/packages/fmf/src/inc' trial
echo '#define VALUE 11' > 'local lib/src/inc/value.h'
echo '#define EXTRA 5' > 'local lib/packages/fmf/src/inc/extra.h'
cd trial
makeshift init --yes > "$tmp/log"
makeshift +dep formats --path '../local lib'
printf 'BUILD_EXE := 1\nBUILD_STATIC := 1\nBUILD_SHARED := 1\n' > options
cat makefile >> options
mv options makefile
mkdir -p src/lib/a src/lib/b src/bin src/inc tst
echo '#error tests are not library sources' > tst/test.cpp
cat > src/lib/a/value.c <<'C'
#include <formats/value.h>
int value(void) { return VALUE; }
C
echo 'int another(void) { return 7; }' > src/lib/b/value.c
cat > src/lib/total.cpp <<'CPP'
#include "delta.h"
#include <formats/fmf/extra.h>
extern "C" int value(void);
extern "C" int total() { return value() + EXTRA + DELTA; }
CPP
echo '#define DELTA 1' > src/inc/delta.h
cat > src/bin/main.cpp <<'CPP'
#include <cstdio>
extern "C" int total();
int main() { std::printf("%d\n", total()); }
CPP
out=build/$target/gcc/debug/trial
work=src/bld/$target/gcc/debug/.work/trial
build
[ "$("$out/bin/trial")" = 17 ]
[ -s "$out/lib/libtrial.a" ]
[ -s "$out/lib/libtrial.$ext" ]
[ -s "$work/obj/lib/a/value.c.o" ]
[ -s "$work/obj/lib/b/value.c.o" ]
[ -s "$work/pic/lib/total.cpp.o" ]
[ "$(ar t "$out/lib/libtrial.a" | grep -c '^value.c.o$')" -eq 2 ]
if ar t "$out/lib/libtrial.a" | grep -q main; then exit 1; fi
# Both formats must be consumable by an independent C++ program.
for format in a "$ext"; do
    g++ src/bin/main.cpp "$out/lib/libtrial.$format" -o "$tmp/use"
    [ "$(LD_LIBRARY_PATH="$out/lib" DYLD_LIBRARY_PATH="$out/lib" "$tmp/use")" = 17 ]
done
noop
echo '#define DELTA 2' > src/inc/delta.h
build
[ "$("$out/bin/trial")" = 18 ]
grep -q ' -c src/lib/total.cpp ' "$tmp/log"
if grep -q ' -c src/lib/a/value.c ' "$tmp/log"; then exit 1; fi
echo '#define VALUE 12' > '../local lib/src/inc/value.h'
build
[ "$("$out/bin/trial")" = 19 ]
build CFLAGS=-Wall
grep -q ' -c src/lib/a/value.c ' "$tmp/log"
if grep -q ' -c src/lib/total.cpp ' "$tmp/log"; then exit 1; fi
noop CFLAGS=-Wall
build CFLAGS=-Wall LDLIBS=-lm
grep -q ' -lm' "$tmp/log"
if grep -q ' -c ' "$tmp/log"; then exit 1; fi
mv src/lib/b/value.c "$tmp/removed.c"
build CFLAGS=-Wall LDLIBS=-lm
[ "$(ar t "$out/lib/libtrial.a" | grep -c '^value.c.o$')" -eq 1 ]
mv "$tmp/removed.c" src/lib/b/value.c
build CFLAGS=-Wall LDLIBS=-lm
[ "$(ar t "$out/lib/libtrial.a" | grep -c '^value.c.o$')" -eq 2 ]
build MODE=release
[ -x build/"$target"/gcc/release/trial/bin/trial ]
grep -q -- '-O2 -DNDEBUG' "$tmp/log"
if command -v clang++ >/dev/null; then
    build TOOLCHAIN=clang
    [ "$(build/"$target"/clang/debug/trial/bin/trial)" = 19 ]
    noop TOOLCHAIN=clang
fi
[ ! -e bld ]
reject clean SRC_DIR=../outside
reject MODE=missing
reject BUILD_STATIC=bad
reject 'BUILD_STATIC=0 1'
reject CXX=compiler-does-not-exist
reject BUILD_DIR=../outside
reject clean all
build clean
[ ! -d "$out" ]
[ ! -d "$work" ]
[ -x build/"$target"/gcc/release/trial/bin/trial ]
[ -f dep/formats/src/inc/value.h ]
[ -f build/deps/links.state ]
# Even valid ownership markers in the old root must not authorise cleanup.
legacy=${work#src/}
archive=bld/$target/gcc/debug/.dist
mkdir -p "$legacy" "$archive"
printf '%s\n' "$legacy" > "$legacy/.makeshift-output"
printf '%s\n' "$out" > "$legacy/.products"
printf '%s\n' "$archive" > "$archive/.makeshift-output"
build clean
[ -s "$legacy/.products" ]
[ -s "$archive/.makeshift-output" ]

# A profile from the old layout can still be cleaned using its original marker.
mkdir -p "$out/obj"
printf '%s\n' "$out" > "$out/.makeshift-output"
reject
grep -q 'make clean' "$tmp/error"
build clean
[ ! -d "$out" ]

mkdir -p "$work/headers" "$tmp/unmanaged"
printf '%s\n' "$work" > "$work/.makeshift-output"
ln -s "$tmp/unmanaged" "$work/headers/project"
reject
[ ! -L "$tmp/unmanaged/formats" ]
unlink "$work/headers/project"
build rebuild
[ "$("$out/bin/trial")" = 19 ]
[ -z "$(find '../local lib' -name '*.o' -print)" ]

cd "$tmp"
mkdir defaults
cd defaults
printf 'PROJECT := unit\ninclude %s/makeshift2/makeshift.mk\n' "$MAKESHIFT_HOME" > makefile
mkdir -p src/lib
echo 'int function(void){return 1;}' > src/lib/code.c
build BUILD_DIR=custom
[ -f custom/"$target"/gcc/debug/unit/lib/libunit.a ]
mkdir -p src/bin
echo 'int main(void){return 0;}' > src/bin/main.c
build
[ -x build/"$target"/gcc/debug/unit/bin/unit ]
[ ! -e build/"$target"/gcc/debug/unit/lib/libunit.a ]
mkdir -p other/"$target"/gcc/debug/unit
touch other/"$target"/gcc/debug/unit/unrelated
reject clean BUILD_DIR=other
[ -f other/"$target"/gcc/debug/unit/unrelated ]
ln -s "$tmp/local lib" linked
reject BUILD_DIR=linked
[ ! -e "$tmp/local lib/$target" ]
touch "build/$target/gcc/debug/unit/bin/unrelated"
build clean
[ -f "build/$target/gcc/debug/unit/bin/unrelated" ]
[ ! -e "build/$target/gcc/debug/unit/bin/unit" ]
[ -s "custom/$target/gcc/debug/unit/lib/libunit.a" ]
printf 'Build engine tests passed.\n'
