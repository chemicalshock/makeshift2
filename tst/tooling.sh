#!/bin/sh
# --------------------------------------------------------------------
# !\file tooling.sh
# !\brief Exercise test programs, build hooks, IDE output and staged files.
# Copyright (c) 2026. Colin J.D. Stewart. All rights reserved
# --------------------------------------------------------------------
set -eu
project=$(CDPATH= cd -P "$(dirname "$0")/.." && pwd -P)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export HOME=$tmp TMPDIR=$tmp GIT_ALLOW_PROTOCOL=''
export MAKESHIFT_HOME=$HOME/.makeshift PATH="$HOME/.makeshift/bin:$PATH"
sh "$project/install.sh" </dev/null > "$tmp/log"
reject() {
    if "$@" > "$tmp/log" 2>&1; then cat "$tmp/log"; exit 1; fi
}
mkdir "$tmp/with spaces"
cd "$tmp/with spaces"
mkdir trial
cd trial
makeshift init --yes
cat > settings <<'MAKE'
BUILD_STATIC := 1
BUILD_SHARED := 1
BUILD_EXE := 1
PRE_BUILD := echo before >> hooks
POST_BUILD := echo after >> hooks
CPPFLAGS := -DNAME='"a b"'
TEST_CPPFLAGS := -DTESTING
TEST_EXCLUDE := tst/disabled.cpp
TEST_ARGS := --trial
MAKE
cat makefile >> settings
mv settings makefile
mkdir -p src/inc/nested src/lib src/bin tst/ut
echo 'int answer(void);' > src/inc/nested/api.h
echo '#include <nested/api.h>
int answer(void){return 42;}' > src/lib/value.c
echo 'int main(){return 0;}' > src/bin/main.cpp
echo '#error disabled test compiled' > tst/disabled.cpp
echo '#include <nested/api.h>
#ifndef TESTING
#error missing test flag
#endif
int main(int argc,char **argv){return answer()!=42 || argc!=2;}' > tst/ut/value.c
echo '#include <string>
int main(){return std::string(NAME)!="a b";}' > tst/name.cpp
make -j4 all test compdb VERBOSE=1 > "$tmp/build"
printf 'before\nafter\n' | cmp - hooks
grep -q 'tst/ut/value.c' compile_commands.json
if command -v python3 >/dev/null; then
    python3 - "$tmp/build" <<'PY'
import json, os, sys
commands = open(sys.argv[1]).read().splitlines()
entries = json.load(open("compile_commands.json"))
assert len(entries) == 5
for entry in entries:
    assert entry["directory"] == os.getcwd()
    assert entry["command"] in commands, entry
    assert os.path.isfile(entry["output"])
PY
fi
make test VERBOSE=1 > "$tmp/log"
if grep -Eq ' -c | -o ' "$tmp/log"; then exit 1; fi
# System tests can run alone, including from a project path containing spaces.
mkdir -p checks/sy
cat > checks/sy/runner <<'RUNNER'
#!/bin/sh
set -eu
test "$1" = --trial
test "$MAKESHIFT_TEST_EXE" = "$PWD/$(echo build/*/gcc/release/trial/bin/trial)"
"$MAKESHIFT_TEST_EXE"
echo ran >> system.log
RUNNER
reject make test TEST_DIR=checks
grep -q 'runner must be executable' "$tmp/log"
chmod +x checks/sy/runner
make -j4 test TEST_DIR=checks MODE=release
printf 'ran\n' | cmp - system.log
reject make test TEST_DIR=checks TEST_EXCLUDE=checks/sy/runner
grep -q 'No C or C++ tests' "$tmp/log"
if command -v python3 >/dev/null; then
    printf '%s\n' '#!/usr/bin/env python3' 'import sys' 'sys.exit(0 if sys.argv[1:] == ["--trial"] else 1)' > checks/sy/runner
    make test TEST_DIR=checks
fi
echo '#include <stdio.h>
int main(void)
{
    puts("Native runner failed deliberately");
    return 9;
}' > runner.c
cc runner.c -o checks/sy/runner
reject make test TEST_DIR=checks
grep -q 'Native runner failed deliberately' "$tmp/log"
echo 'int main(){return 3;}' > tst/bad.c
reject make test
reject make test TEST_DIR=missing
reject make PRE_BUILD=false
reject make POST_BUILD=false
make package VERSION=1.2.3
tar -tzf build/*/gcc/debug/.dist/trial-1.2.3.tar.gz > "$tmp/members"
grep -q 'include/trial/nested/api.h' "$tmp/members"
grep -q 'bin/trial' "$tmp/members"
stage="$tmp/stage dir"
mkdir -p "$stage/usr/bin"
echo unrelated > "$stage/usr/bin/trial"
reject make install PREFIX=/usr DESTDIR="$stage"
[ ! -d "$stage/usr/lib" ]
mv "$stage/usr/bin/trial" "$stage/usr/bin/keep"
make install PREFIX=/usr DESTDIR="$stage"
"$stage/usr/bin/trial"
cmp src/inc/nested/api.h "$stage/usr/include/trial/nested/api.h"
[ -f "$stage/usr/lib/libtrial.a" ]
[ ! -e bld ]
mkdir bld
cp -R build/install bld/install
make install PREFIX=/usr DESTDIR="$stage"
[ -d build/install ]
[ -d bld/install ]
echo modified >> "$stage/usr/include/trial/nested/api.h"
reject make uninstall PREFIX=/usr DESTDIR="$stage"
[ -e "$stage/usr/bin/trial" ]
cp src/inc/nested/api.h "$stage/usr/include/trial/nested/api.h"
make clean
[ ! -d build/*/gcc/debug/.dist ]
echo 'unavailable = path:../missing' >> .deps
make uninstall PREFIX=/usr DESTDIR="$stage"
[ ! -e "$stage/usr/lib/libtrial.a" ]
[ ! -e "$stage/usr/bin/trial" ]
[ -f bld/install/*/trial.list ]
[ ! -e "$stage/usr/include/trial/nested/api.h" ]
grep -qx unrelated "$stage/usr/bin/keep"
ln -s "$stage" "$tmp/redirect"
reject make uninstall PREFIX=/usr DESTDIR="$tmp/redirect"
printf 'Developer tooling tests passed.\n'
