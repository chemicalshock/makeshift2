#!/bin/sh
# --------------------------------------------------------------------
#
# !\file tst/init.sh
# !\brief Exercise project initialisation with an isolated installation.
# !\author Colin J.D. Stewart
#
# --------------------------------------------------------------------
#             Copyright (c) 2026. Colin J.D. Stewart
#                     All rights reserved
# --------------------------------------------------------------------
set -eu
project=$(CDPATH= cd "$(dirname "$0")/.." && pwd -P)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export HOME="$tmp/home" GIT_ALLOW_PROTOCOL=''
export MAKESHIFT_HOME="$HOME/.makeshift"
mkdir "$HOME"
sh "$project/install.sh" </dev/null > "$tmp/install.log"
export PATH="$MAKESHIFT_HOME/bin:$PATH"
mkdir "$tmp/parent with spaces"
cd "$tmp/parent with spaces"
makeshift --help | grep -q init
makeshift init --help | grep -q -- '--yes'
[ ! -e .deps ]

expect_failure() {
    if makeshift init "$@" > "$tmp/error" 2>&1; then
        cat "$tmp/error"
        exit 1
    fi
}

mkdir fracture-formats
(
    cd fracture-formats
    ln -s "$tmp/absent" bld
    expect_failure --unknown
    [ ! -e .deps ]
    makeshift init --yes
    grep -Fxq 'PROJECT := fracture-formats' makefile
    grep -Fxq 'TARGETS := native' makefile
    grep -Fxq 'include dep/makeshift2/makeshift.mk' makefile
    grep -Fxq 'makeshift2 = path:~/.makeshift/makeshift2' .deps
    [ dep/makeshift2 -ef "$MAKESHIFT_HOME/makeshift2" ]
    [ -s build/deps/links.state ]
    printf '/dep/\n/build/\n/src/bld/\n/packages/*/src/bld/\n/.deps.local\n.fdsync/\n.fdsync-init-*/\n' | cmp - .gitignore
    git init -q
    mkdir -p .fdsync nested/.fdsync nested/.fdsync-init-test
    touch .fdsync/state.db nested/.fdsync/workspace.id nested/.fdsync-init-test/state.db .fdsyncignore
    git ls-files --others --exclude-per-directory=.gitignore -- .fdsync nested .fdsyncignore > "$tmp/visible"
    printf '.fdsyncignore\n' | cmp - "$tmp/visible"
    printf 'probe: ; @echo $(PROJECT)\n' > "$tmp/probe.mk"
    [ "$(make -s -f makefile -f "$tmp/probe.mk" probe)" = fracture-formats ]
    cksum .deps .gitignore makefile build/deps/links.state > "$tmp/before"
    makeshift init --yes
    cksum .deps .gitignore makefile build/deps/links.state | cmp - "$tmp/before"
)

mkdir existing
(
    cd existing
    printf 'keep' > Makefile
    printf '/dep/\nkeep' > .gitignore
    makeshift init --yes
    [ "$(cat Makefile)" = keep ]
    printf '/dep/\nkeep\n/build/\n/src/bld/\n/packages/*/src/bld/\n/.deps.local\n.fdsync/\n.fdsync-init-*/\n' | cmp - .gitignore
    echo custom >> .deps
    expect_failure --yes
    grep -Fxq custom .deps
)
mkdir -p collision/dep/makeshift2
(
    cd collision
    touch dep/makeshift2/keep
    expect_failure --yes
    [ -f dep/makeshift2/keep ]
    [ ! -e .gitignore ]
    [ ! -e .deps ]
    [ ! -e makefile ]
)
case "$(uname -s)" in
    Linux|Darwin)
        mkdir -p unmanaged/dep unsafe
        ln -s "$MAKESHIFT_HOME/makeshift2" unmanaged/dep/makeshift2
        (cd unmanaged && makeshift init --yes)
        [ ! -e unmanaged/build/deps/links.state ]
        ln -s "$tmp" unsafe/dep
        (cd unsafe; expect_failure --yes)
        [ ! -e "$tmp/makeshift2" ]
        ln -s "$tmp/absent" unsafe/.gitignore
        (cd unsafe; expect_failure --yes)
        [ ! -e "$tmp/absent" ] ;;
esac
export MAKESHIFT_HOME="$tmp/custom home"
sh "$project/install.sh" </dev/null > "$tmp/install.log"
export PATH="$MAKESHIFT_HOME/bin:$PATH"
mkdir custom
(cd custom && makeshift init --yes)
grep -Fxq "makeshift2 = path:$MAKESHIFT_HOME/makeshift2" custom/.deps
if [ "$(uname -s)" = Linux ] && command -v script >/dev/null; then
    export SHELL=/bin/sh
    mkdir prompts skip invalid
    (cd prompts && printf 'my-lib\nvendor/\ny\n' | script -qec 'makeshift init' /dev/null > "$tmp/log")
    grep -Fxq 'PROJECT := my-lib' prompts/makefile
    grep -Fxq 'include vendor/makeshift2/makeshift.mk' prompts/makefile
    (cd prompts && makeshift init --yes)
    (cd skip && printf '\n\nn\n' | script -qec 'makeshift init' /dev/null > "$tmp/log")
    [ ! -e skip/makefile ]
    [ -f skip/.deps ]
    if (cd invalid && printf '\n../outside\n' | script -qec 'makeshift init' /dev/null > "$tmp/log"); then exit 1; fi
    [ ! -e outside ]
fi
printf 'Initialisation tests passed.\n'
