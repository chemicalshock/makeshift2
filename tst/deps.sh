#!/bin/sh
# --------------------------------------------------------------------
# !\file tst/deps.sh
# !\brief Exercise dependency editing with disposable projects.
# Copyright (c) 2026. Colin J.D. Stewart. All rights reserved
# --------------------------------------------------------------------
set -eu
project=$(CDPATH= cd -P "$(dirname "$0")/.." && pwd -P)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export HOME=$tmp MAKESHIFT_HOME="$tmp/.makeshift" GIT_ALLOW_PROTOCOL=''
export PATH="$MAKESHIFT_HOME/bin:$PATH"
sh "$project/install.sh" </dev/null > "$tmp/log"
mkdir "$tmp/format-test" "$tmp/source files"
cd "$tmp/format-test"
makeshift init --yes > "$tmp/log"
cp .deps "$tmp/original"
reject() {
    cp .deps "$tmp/before"
    if makeshift "$@" </dev/null > "$tmp/log" 2>&1; then cat "$tmp/log"; exit 1; fi
    cmp .deps "$tmp/before"
    [ ! -e .makeshift-deps.lock ]
}
# Detect origin without network access or accidentally selecting a parent checkout.
git init -q '../local repo'
git -C '../local repo' remote add origin git@example.org:group/local.git
mkdir '../local repo/subdir'
printf 'auto\n3\n../local repo\nbranch\nmain\n\nn\n' | makeshift +dep 2>"$tmp/prompts"
if grep -q 'Git URL:' "$tmp/prompts"; then exit 1; fi
grep -Fxq 'auto = git:git@example.org:group/local.git | branch:main | path:../local repo' .deps
makeshift deps add direct --path '~/local repo' --optional
grep -Fxq 'direct = git:git@example.org:group/local.git | path:~/local repo | optional:true' .deps
makeshift +dep plain --local --path '../local repo'
grep -Fxq 'plain = path:../local repo' .deps
makeshift +dep subdir --path '../local repo/subdir'
grep -Fxq 'subdir = path:../local repo/subdir' .deps
makeshift +dep manual --path '../local repo' --git ssh://git@example.org/other.git
grep -Fxq 'manual = path:../local repo | git:ssh://git@example.org/other.git' .deps
git -C '../local repo' remote set-url origin https://user:secret@example.org/private
reject +dep unsafe --path '../local repo'
if grep -q secret "$tmp/log"; then exit 1; fi
git -C '../local repo' remote remove origin
printf 'fallback\n3\n../local repo\nssh://git@example.org/lib.git\n\n\nn\n' | makeshift +dep 2>"$tmp/prompts"
grep -q 'Git URL:' "$tmp/prompts"
grep -Fxq 'fallback = git:ssh://git@example.org/lib.git | path:../local repo' .deps
cp "$tmp/original" .deps
makeshift +dep shocktest --path '../source files'
grep -Fxq 'shocktest = path:../source files' .deps
makeshift deps add fmt --git 'https://example.org/a.git?x=y' --tag 1.0 --optional
makeshift init --yes > "$tmp/log"
reject +dep ShockTest --path ../bad
reject +dep wrong --git foo --branch next --tag v1
reject +dep wrong --path abc --tag v1
reject +dep wrong --git foo --commit bad
reject +dep wrong --git https://user:password@example.org/git
reject +dep broken --path 'ab|git:foo'
reject +dep broken --path 'ab
injected = path:foo'
reject +dep duplicate --path x --path y
reject +dep collision --path x --destination dep/shocktest
reject -dep unknown --yes
makeshift +dep literal --path '$(touch INJECTED)\test #a=b'
[ ! -e INJECTED ]
grep -Fq '$(touch INJECTED)\test #a=b' .deps
makeshift -dep literal --yes
printf 'local\n1\n../source files\n\nn\n' | makeshift +dep
printf 'remote\n2\nssh://git@example.org/x\ntag\n2.0\nthird party/remote\ny\n' | makeshift deps add
printf 'mixed\n3\n../repo\nssh://git@example.org/y\nbranch\nmain\n\nn\n' | makeshift +dep
grep -Fxq 'local = path:../source files' .deps
grep -Fxq 'remote = git:ssh://git@example.org/x | tag:2.0 | destination:third party/remote | optional:true' .deps
grep -Fxq 'mixed = git:ssh://git@example.org/y | branch:main | path:../repo' .deps
cp .deps "$tmp/unchanged"
printf '2\nn\n' | makeshift -dep
cmp .deps "$tmp/unchanged"
printf '2\ny\n' | makeshift -dep
[ -d '../source files' ]
cat > .deps.lock <<'LOCK'
@version = 1
fmt = git:https://example.org/a.git?x=y | tag:1.0 | commit:0123456789abcdef0123456789abcdef01234567
remote = git:ssh://git@example.org/x | tag:2.0 | commit:0123456789abcdef0123456789abcdef01234567
LOCK
makeshift deps remove fmt --yes
if grep -q '^fmt =' .deps.lock; then exit 1; fi
grep -q '^remote =' .deps.lock
makeshift -dep remote --yes
makeshift -dep mixed --yes
makeshift -dep local --yes
cmp .deps "$tmp/original"
printf '# Comment\r\nwin = path:C:\\Development\\src' >> .deps
makeshift +dep final --path ~/dep
makeshift -dep final --yes
grep -Fq 'win = path:C:\Development\src' .deps
printf 'bad = path:x | unknown:foo\n' >> .deps
reject +dep valid --path ../ok
cp "$tmp/original" .deps

case "$(uname -s)" in
    Linux|Darwin)
        touch '../source files/keep'
        makeshift +dep lib --path '../source files'
        ln -s "$tmp/source files" dep/lib
        makeshift -dep lib --clean --yes
        [ -L dep/lib ]
        makeshift +dep lib --path '../source files'
        printf 'symlink\t%s/dep/lib\t%s/other\n' "$(pwd -P)" "$tmp" >> build/deps/links.state
        reject -dep lib --clean --yes
        [ -L dep/lib ]
        sed '$d' build/deps/links.state > "$tmp/state"
        printf 'symlink\t%s/dep/lib\t%s/source files\n' "$(pwd -P)" "$tmp" >> "$tmp/state"
        cp "$tmp/state" build/deps/links.state
        makeshift -dep lib --clean --yes
        [ ! -L dep/lib ]
        [ -f '../source files/keep' ]
        [ "$(wc -l < build/deps/links.state)" -eq 1 ] ;;
esac
printf 'Dependency edit tests passed.\n'
