#!/bin/sh
# --------------------------------------------------------------------
# !\file tst/dependency_commands.sh
# !\brief Exercise dependency inspection, cleanup and explicit pin updates.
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
git init -q upstream
git -C upstream config user.email test@example.org
git -C upstream config user.name Tester
commit_version() {
    echo "$1" > "$tmp/upstream/version"
    git -C "$tmp/upstream" add version
    git -C "$tmp/upstream" commit -qm "$1"
}
reject() {
    if "$@" > "$tmp/error" 2>&1; then cat "$tmp/error"; exit 1; fi
    [ ! -e .makeshift-deps.lock ]
}
commit_version one
first=$(git -C upstream rev-parse HEAD)
branch=$(git -C upstream symbolic-ref --short HEAD)
git -C upstream tag -a moving -m initial
git clone -q "$tmp/upstream" 'user repo'
mkdir consumer
cd consumer
makeshift init --yes
makeshift +dep named --git "$tmp/upstream" --branch "$branch"
makeshift +dep latest --git "$tmp/upstream"
makeshift +dep fixed --git "$tmp/upstream" --commit "$first"
makeshift +dep tagged --git "$tmp/upstream" --tag moving
makeshift +dep user --path '../user repo'
makeshift +dep missing --local --path ../optional --optional
make deps-list > "$tmp/list"
grep -q 'named.*unlocked' "$tmp/list"
grep -q 'missing.*skipped' "$tmp/list"
reject makeshift deps check
[ ! -e .deps.lock ]
[ ! -e "$MAKESHIFT_HOME/cache" ]
[ ! -e dep/named ]
make deps-lock
[ ! -e dep/named ]
[ ! -e "$MAKESHIFT_HOME/cache/checkouts" ]
[ "$(grep -c "$first" .deps.lock)" -eq 5 ]
cp .deps.lock "$tmp/original"
reject makeshift deps check
makeshift deps --offline
makeshift deps check > "$tmp/report"
grep -q "named.*ready.*$first" "$tmp/report"
cp build/deps/links.state "$tmp/state"
commit_version two
second=$(git -C ../upstream rev-parse HEAD)
git -C ../upstream tag -fa moving -m changed
makeshift deps lock
cmp .deps.lock "$tmp/original"
reject makeshift deps update bad
reject makeshift deps update named --offline
cmp .deps.lock "$tmp/original"
cmp build/deps/links.state "$tmp/state"
make deps-update DEP=named
grep -q "^named .*commit:$second" .deps.lock
[ "$(grep -c "$first" .deps.lock)" -eq 4 ]
[ "$(cat dep/named/version)" = two ]
[ "$(cat dep/latest/version)" = one ]
echo edits >> '../user repo/version'
cksum '../user repo/.git/index' > "$tmp/index"
makeshift deps update
grep -q "^latest .*commit:$second" .deps.lock
grep -q "^tagged .*commit:$second" .deps.lock
grep -q "^fixed .*commit:$first" .deps.lock
grep -q "^user .*commit:$second" .deps.lock
[ "$(cat dep/tagged/version)" = two ]
[ "$(cat dep/fixed/version)" = one ]
grep -q edits '../user repo/version'
[ "$(git -C '../user repo' rev-parse HEAD)" = "$first" ]
reject makeshift deps check
grep -q 'user.*dirty' "$tmp/error"
cksum '../user repo/.git/index' | cmp - "$tmp/index"
cp .deps.lock "$tmp/current"
mv ../upstream ../gone
reject makeshift deps update named
cmp .deps.lock "$tmp/current"
makeshift deps list
makeshift deps lock --offline
cmp .deps.lock "$tmp/current"
case "$(uname -s)" in
    Linux|Darwin)
        mkdir ../manual
        ln -s "$tmp/manual" dep/manual
        unlink dep/latest
        ln -s "$tmp/manual" dep/latest
        reject makeshift deps clean
        [ -L dep/makeshift2 ]
        [ -L dep/named ]
        unlink dep/latest
        make deps-clean
        [ -L dep/manual ]
        [ ! -L dep/named ]
        [ ! -L dep/makeshift2 ]
        [ ! -e build/deps/links.state ]
        [ -d "$MAKESHIFT_HOME/cache/checkouts" ]
        cmp .deps.lock "$tmp/current"
        grep -q edits '../user repo/version'
        makeshift deps clean
        reject make deps-check
        make deps-list > "$tmp/list"
        [ ! -e dep/named ]
        makeshift deps --offline
        [ "$(cat dep/named/version)" = two ] ;;
esac
# Reconcile a changed selector from cache without changing links until resolve.
sed 's/ | tag:moving/ | commit:'"$first"'/' .deps > next
mv next .deps
reject makeshift deps check
grep -q 'lock-mismatch' "$tmp/error"
printf 'obsolete = git:removed | commit:%s\n' "$first" >> .deps.lock
makeshift deps lock --offline
if grep -q '^obsolete' .deps.lock; then exit 1; fi
grep -q "^tagged .*commit:$first" .deps.lock
[ "$(cat dep/tagged/version)" = two ]
makeshift deps --offline
[ "$(cat dep/tagged/version)" = one ]
printf 'Dependency command tests passed.\n'
