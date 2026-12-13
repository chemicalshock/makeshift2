#!/bin/sh
# --------------------------------------------------------------------
# !\file windows.sh
# !\brief Exercise native junctions and a MinGW build from MSYS2.
# Copyright (c) 2026. Colin J.D. Stewart. All rights reserved
# --------------------------------------------------------------------
set -eu
case "$(uname -s)" in MINGW*|MSYS*) ;; *) exit 77 ;; esac
project=$(CDPATH= cd -P "$(dirname "$0")/.." && pwd -P)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
cd "$tmp"
export HOME=$PWD MAKESHIFT_HOME=$PWD/.makeshift GIT_ALLOW_PROTOCOL=''
mkdir framework
cp -R "$project"/core "$project"/modules "$project"/tools "$project"/toolchains "$project"/makeshift.mk framework/
project=$PWD/framework
mkdir -p fixture/src/bin fixture/src/lib fixture/tst 'library dir/src/inc'
echo '#define VALUE 42' > 'library dir/src/inc/value.h'
cd fixture
printf '@destination = dep\nmakeshift2 = path:%s\nlib = path:../library dir\n' "$project" > .deps
deps() { sh "$project/tools/deps/deps.sh" "$@"; }
deps resolve
grep -q '^junction' build/deps/links.state
deps check
printf 'PROJECT := fixture\nBUILD_EXE := 1\nBUILD_STATIC := 1\nBUILD_SHARED := 1\ninclude dep/makeshift2/makeshift.mk\n' > makefile
echo '#include <lib/value.h>
int value(void){return VALUE;}' > src/lib/value.c
echo 'extern "C" int value(); int main(){return value()!=42;}' > src/bin/main.cpp
cp src/bin/main.cpp tst/check.cpp
mkdir -p tst/sy
echo '#include <stdio.h>
int main(void)
{
    puts("Native system runner passed");
    return 0;
}' > runner.c
gcc runner.c -o tst/sy/runner.exe
make -j2 all test compdb > "$tmp/build.log"
grep -q 'Native system runner passed' "$tmp/build.log"
out=build/windows-$(uname -m)/gcc/debug/fixture
"$out/bin/fixture.exe"
[ -s "$out/lib/libfixture.dll" ]
[ -s "$out/lib/libfixture.a" ]
make clean
deps clean
[ ! -e dep/lib ]
[ -f '../library dir/src/inc/value.h' ]
echo 'Native Windows tests passed.'
