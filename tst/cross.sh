#!/bin/sh
# -------------------------------------------------------------
#
#!\file cross.sh
#!\brief Verify native and Windows profiles from the same project.
#!\author Colin J.D. Stewart
#
# -------------------------------------------------------------
#
#           Copyright (c) 2026. Colin J.D. Stewart.
#                   All rights reserved
#
# -------------------------------------------------------------

set -eu
[ "$(uname -s)" = Linux ] || exit 0
project=$(CDPATH= cd -P "$(dirname "$0")/.." && pwd -P)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
cd "$tmp"
mkdir -p src/bin src/lib
printf 'PROJECT := demo\nTARGETS := linux\nBUILD_EXE := 1\nBUILD_SHARED := 1\nBUILD_STATIC := 1\ninclude %s/makeshift.mk\n' "$project" > makefile
echo 'int value(void) { return 42; }' > src/lib/value.c
echo 'extern "C" int value(); int main() { return value() != 42; }' > src/bin/main.cpp

reject() {
    if make "$@" > log 2>&1; then
        cat log
        exit 1
    fi
}

native=build/linux-$(uname -m)/gcc/debug/demo
windows=build/windows-x86_64/gcc/debug/demo
mkdir tst
cp src/bin/main.cpp tst/check.cpp
make -j2
"$native/bin/demo"
[ ! -e build/windows-x86_64 ]
make test compdb
make clean
[ ! -e "$native/bin/demo" ]
reject TARGETS='linux native'
reject TARGETS='native unknown'
reject TARGETS='windows windows-x86_64'
reject TARGETS='native windows' install
reject TARGET_PLATFORM=windows test
reject TARGET_PLATFORM=windows CROSS_COMPILE=missing-tool-
grep -q 'missing-tool-gcc' log
reject TARGET_PLATFORM=windows TARGET_ARCH=$(uname -m) CC=gcc
grep -q 'does not target Windows' log
make TARGETS='native windows-i686' clean
for tool in gcc g++ ar objdump; do
    if ! command -v "x86_64-w64-mingw32-$tool" >/dev/null; then
        echo 'Skipping Windows binary checks. Install the x86_64 MinGW-w64 toolchain.'
        exit 0
    fi
done
sed -i 's/^TARGETS := linux$/TARGETS := linux windows/' makefile
make -j2 VERBOSE=1 > log
grep -q 'x86_64-w64-mingw32-ar rcs' log
"$native/bin/demo"
for binary in "$windows/bin/demo.exe" "$windows/lib/libdemo.dll" "$windows/lib/libdemo.a"; do
    x86_64-w64-mingw32-objdump -f "$binary" | grep -Eq 'file format pei?-x86-64'
done
make TARGET_PLATFORM=windows TARGET_ARCH=x86_64 clean
[ ! -e "$windows/bin/demo.exe" ]
"$native/bin/demo"
make TARGETS=linux test
[ ! -e "$windows/bin/demo.exe" ]
make package
[ -s build/windows-x86_64/gcc/debug/.dist/demo.tar.gz ]
make clean
[ ! -e "$native/bin/demo" ]
[ ! -e "$windows/bin/demo.exe" ]
