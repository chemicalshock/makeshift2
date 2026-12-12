#!/bin/sh
# --------------------------------------------------------------------
# !\file tst/frozen.sh
# !\brief Test pinned builds, nested submodules and read-only cache commands.
# Copyright (c) 2026. Colin J.D. Stewart. All rights reserved
# --------------------------------------------------------------------
set -eu
project=$(CDPATH= cd -P "$(dirname "$0")/.." && pwd -P)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export HOME=$tmp MAKESHIFT_HOME=$tmp/.makeshift PATH="$tmp/.makeshift/bin:$PATH"
export GIT_CONFIG_NOSYSTEM=1 GIT_ALLOW_PROTOCOL=file
sh "$project/install.sh" </dev/null > "$tmp/log"
cd "$tmp"
reject() {
    if "$@" > "$tmp/error" 2>&1; then cat "$tmp/error"; exit 1; fi
    [ ! -e .makeshift-deps.lock ]
}
repo() {
    git init -q "$1"
    git -C "$1" config user.email test@example.org
    git -C "$1" config user.name Tester
    echo "$1" > "$1/content"
    git -C "$1" add content
    git -C "$1" commit -qm first
}
makeshift deps cache list
makeshift deps cache verify --cache "$tmp/another cache"
[ ! -e "$MAKESHIFT_HOME/cache" ]
[ ! -e "$tmp/another cache" ]
repo leaf
repo nested
repo upstream
git -C nested submodule add -q "$tmp/leaf" leaf
git -C nested commit -qm leaf
git -C upstream submodule add -q "$tmp/nested" 'sub dir'
git -C upstream commit -qm nested
top=$(git -C upstream rev-parse HEAD)
echo later > leaf/content
git -C leaf commit -qam later
mkdir consumer
cd consumer
makeshift init --yes > "$tmp/log"
makeshift +dep plain --git "$tmp/upstream"
makeshift +dep tree --git "$tmp/upstream" --recursive
reject makeshift deps --frozen
grep -q 'Path-only' "$tmp/error"
reject make DEPS_FROZEN=1 DEPS_ALLOW_LOCAL=1
grep -q 'matching .deps.lock' "$tmp/error"
[ ! -e .deps.lock ]
[ ! -e "$MAKESHIFT_HOME/cache" ]
reject makeshift deps lock --frozen
reject makeshift deps update --frozen
makeshift deps lock
grep -q "^tree .*commit:$top | recursive:true" .deps.lock
cp .deps.lock "$tmp/lock"
echo 'tree = path:../missing' > .deps.local
reject makeshift deps --frozen --allow-local --offline
[ ! -e dep/tree ]
[ ! -e dep/plain ]
make DEPS_FROZEN=1 DEPS_ALLOW_LOCAL=1
[ "$(cat 'dep/tree/sub dir/leaf/content')" = leaf ]
[ ! -e 'dep/plain/sub dir/content' ]
[ ! dep/tree -ef dep/plain ]
cmp .deps.lock "$tmp/lock"
makeshift deps check --frozen --allow-local
makeshift deps cache list > "$tmp/list"
grep -q 'recursive.*present' "$tmp/list"
grep -q 'checkout.*present' "$tmp/list"
cksum dep/tree/.git/index > "$tmp/index"
makeshift deps cache verify
cksum dep/tree/.git/index | cmp - "$tmp/index"
makeshift deps clean
mv ../upstream ../gone
mv ../leaf ../gone-leaf
mv ../nested ../gone-nested
GIT_ALLOW_PROTOCOL='' makeshift deps --offline --frozen --allow-local
[ "$(cat 'dep/tree/sub dir/leaf/content')" = leaf ]
cmp .deps.lock "$tmp/lock"
echo edits >> 'dep/tree/sub dir/leaf/content'
reject makeshift deps cache verify
grep -q 'dirty' "$tmp/error"
reject makeshift deps --frozen --allow-local --offline
cmp .deps.lock "$tmp/lock"
git -C 'dep/tree/sub dir/leaf' restore content
git -C dep/tree submodule deinit -q -f --all
reject makeshift deps cache verify
grep -q 'submodule-mismatch' "$tmp/error"
reject makeshift deps --offline --frozen --allow-local
git -C dep/plain remote set-url origin https://example.org/different.git
reject makeshift deps cache verify
grep -q 'wrong-origin' "$tmp/error"
cd "$tmp"
mv gone upstream
git clone -q "$tmp/upstream" working
mkdir developer
cd developer
printf 'working = git:%s/upstream | path:../working | recursive:true\n' "$tmp" > .deps
reject makeshift deps
grep -q 'git submodule update' "$tmp/error"
[ ! -e '../working/sub dir/content' ]
printf 'working = git:%s/upstream | path:../working\n' "$tmp" > .deps
makeshift deps lock
cp .deps.lock "$tmp/devlock"
makeshift deps --frozen
echo dirty >> ../working/content
reject makeshift deps --frozen
grep -q 'clean checkout' "$tmp/error"
grep -q dirty ../working/content
git -C ../working restore content
git -C ../working checkout -q --detach HEAD~1
reject makeshift deps --frozen
[ "$(git -C ../working rev-parse HEAD)" != "$top" ]
cmp .deps.lock "$tmp/devlock"
printf 'Frozen, recursive and cache tests passed.\n'
