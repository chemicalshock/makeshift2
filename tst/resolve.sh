#!/bin/sh
# --------------------------------------------------------------------
# !\file tst/resolve.sh
# !\brief Exercise dependency preparation through GNU Make and the standalone CLI.
# Copyright (c) 2026. Colin J.D. Stewart. All rights reserved
# --------------------------------------------------------------------
set -eu
project=$(CDPATH= cd -P "$(dirname "$0")/.." && pwd -P)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export HOME=$tmp MAKESHIFT_HOME="$tmp/.makeshift" GIT_CONFIG_NOSYSTEM=1 GIT_ALLOW_PROTOCOL=file
export PATH="$MAKESHIFT_HOME/bin:$PATH"
sh "$project/install.sh" </dev/null > "$tmp/log"
cd "$tmp"
mkdir 'my lib' 'src $d #1' consumer
cd consumer
makeshift init --yes > "$tmp/log"
cat >> makefile <<'MAKE'
all: compile
compile:
	@test -d dep/lib
	@echo ok >> built
MAKE
reject() {
    if "$@" > "$tmp/error" 2>&1; then cat "$tmp/error"; exit 1; fi
    [ ! -e .makeshift-deps.lock ]
}
makeshift +dep lib --path '../my lib'
makeshift +dep other --path '../src $d #1' --destination 'third party/other'
makeshift +dep maybe --path ../not-yet --optional
makeshift +dep absent --path ../required
reject make -j4
grep -q 'required' "$tmp/error"
[ ! -e dep/lib ]
[ ! -e built ]
make clean help > "$tmp/log"
[ ! -e dep/lib ]
mkdir ../required
make -j4 > "$tmp/log" 2>&1
grep -q 'Skipping optional' "$tmp/log"
[ dep/lib -ef '../my lib' ]
[ 'third party/other' -ef '../src $d #1' ]
[ ! -e dep/maybe ]
[ "$(cat built)" = ok ]
cp build/deps/links.state "$tmp/state"
make --no-print-directory deps
cmp build/deps/links.state "$tmp/state"
makeshift init --yes > "$tmp/log"
unlink dep/lib
make -n deps > "$tmp/log"
[ ! -e dep/lib ]
make --no-print-directory deps
[ dep/lib -ef '../my lib' ]
mkdir ../not-yet
make deps
[ dep/maybe -ef ../not-yet ]
unlink dep/makeshift2
make clean help > "$tmp/log"
[ ! -e dep/makeshift2 ]
make
[ dep/makeshift2 -ef "$MAKESHIFT_HOME/makeshift2" ]
unlink dep/lib
ln -s "$tmp/required" dep/lib
reject make
[ dep/lib -ef ../required ]
unlink dep/lib
makeshift deps
[ dep/lib -ef '../my lib' ]
makeshift -dep lib --yes --clean
[ ! -L dep/lib ]
[ -d '../my lib' ]

cd "$tmp"
git init -q upstream
git -C upstream config user.email test@example.org
git -C upstream config user.name Tester
echo v1 > upstream/content
git -C upstream add content
git -C upstream commit -qm initial
git -C upstream tag -a v1 -m first
first=$(git -C upstream rev-parse HEAD)
branch=$(git -C upstream symbolic-ref --short HEAD)
echo v2 > upstream/content
git -C upstream commit -qam second
mkdir remote
cd remote
makeshift init --yes > "$tmp/log"
makeshift +dep main --git "$tmp/upstream" --branch "$branch"
makeshift +dep tagged --git "$tmp/upstream" --tag v1
makeshift +dep exact --git "$tmp/upstream" --commit "$first"
makeshift +dep explicit --git "$tmp/upstream" --path ../explicit
reject make DEPS_OFFLINE=1
[ ! -e ../explicit ]
make
[ "$(cat dep/main/content)" = v2 ]
[ "$(cat dep/tagged/content)" = v1 ]
[ dep/tagged -ef dep/exact ]
[ dep/explicit -ef ../explicit ]
[ "$(git -C ../explicit remote get-url origin)" = "$tmp/upstream" ]
echo dirty >> ../explicit/content
cp .deps.lock "$tmp/first.lock"
mv ../upstream ../unavailable
unlink dep/main
make DEPS_OFFLINE=1
make
cmp .deps.lock "$tmp/first.lock"
grep -q dirty ../explicit/content
echo modified >> dep/tagged/content
reject make
grep -q 'Modified cache' "$tmp/error"
cd "$tmp"
mkdir mismatch
cd mismatch
makeshift init --yes > "$tmp/log"
makeshift +dep test --git "git@example.org:test.git" --path ../explicit --optional
reject make
grep -q 'Unexpected Git origin' "$tmp/error"
echo 'test = path:../explicit' > .deps.local
make
[ dep/test -ef ../explicit ]
reject make DEPS_NO_LOCAL=1
grep -q dirty ../explicit/content
cd "$tmp"
mkdir legacy
cd legacy
printf 'include %s/makeshift.mk\n' "$MAKESHIFT_HOME/makeshift2" > makefile
make
[ ! -e build ]
printf 'bad = path:foo | bogus:true\n' > .deps
reject make
grep -q '.deps:1:' "$tmp/error"
make clean
printf 'Dependency resolution tests passed.\n'
