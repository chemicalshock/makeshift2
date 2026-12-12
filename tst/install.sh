#!/bin/sh
# --------------------------------------------------------------------
#
# !\file tst/install.sh
# !\brief Exercise installation and updates with an isolated Git repository.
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
export HOME="$tmp/home" MAKESHIFT_REPOSITORY="$tmp/source" GIT_CONFIG_NOSYSTEM=1
unset MAKESHIFT_HOME GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE
mkdir "$HOME"
cd "$tmp"
cp "$project/install.sh" .
git init -q source
mkdir source/tools
cp "$project/tools/makeshift.sh" source/tools/
cp install.sh source/
git -C source add tools/makeshift.sh install.sh
git -C source config user.name Tester
git -C source config user.email test@example.org
commit_revision() {
    echo "$1" > source/makeshift.mk
    git -C source add makeshift.mk
    git -C source commit -qm "$1"
}
install_test() {
    sh install.sh </dev/null >log 2>&1 || { cat log; exit 1; }
}
expect_failure() {
    if sh install.sh </dev/null >log 2>&1; then cat log; exit 1; fi
    grep -F "$1" log >/dev/null || { cat log; exit 1; }
}
commit_revision first
install_test
root=$HOME/.makeshift
checkout=$root/makeshift2
verify_version() {
    [ "$("$root/bin/makeshift" --version)" = "Makeshift2 $(git -C source rev-parse --short HEAD)" ]
}
verify_version
commit_revision second
(
    unset MAKESHIFT_REPOSITORY
    export PATH="$root/bin:$PATH"
    cd "$HOME"
    makeshift --help | grep -q update
    if makeshift update extra >log 2>&1; then exit 1; fi
    makeshift update >log 2>&1
    grep -q 'installation updated' log
)
verify_version
install_test
verify_version
echo edits >> "$checkout/makeshift.mk"
expect_failure 'Local changes'
if "$root/bin/makeshift" update >log 2>&1; then exit 1; fi
grep -q 'Local changes' log
grep -q edits "$checkout/makeshift.mk"
git -C "$checkout" restore makeshift.mk
git -C "$checkout" remote set-url origin "$tmp/other"
expect_failure 'Unexpected origin'
if "$root/bin/makeshift" update >log 2>&1; then exit 1; fi
grep -q 'Unexpected origin' log
git -C "$checkout" remote set-url origin "$MAKESHIFT_REPOSITORY"

export MAKESHIFT_HOME="$tmp/Colin's development folder"
install_test
root=$MAKESHIFT_HOME
verify_version
sed -n '/^export /p' log >settings
( unset MAKESHIFT_HOME; . ./settings; [ "$MAKESHIFT_HOME" = "$root" ]; makeshift --version )
export MAKESHIFT_HOME="$tmp/conflict"
mkdir -p "$MAKESHIFT_HOME/makeshift2"
echo keep > "$MAKESHIFT_HOME/makeshift2/file"
expect_failure 'Unrecognised checkout'
grep -q keep "$MAKESHIFT_HOME/makeshift2/file"
echo keep > "$MAKESHIFT_HOME/bin/makeshift"
expect_failure 'Unrecognised command'
grep -q keep "$MAKESHIFT_HOME/bin/makeshift"

case "$(uname -s)" in
    Linux)
        if command -v script >/dev/null; then
            unset MAKESHIFT_HOME
            launcher_file=$HOME/.makeshift/bin/makeshift.cmd
            export SHELL=/bin/bash
            unset ZDOTDIR
            [ ! -e "$HOME/.bashrc" ]
            printf '\nn\n' | script -qec 'sh install.sh' /dev/null >log
            grep -F "Makeshift home directory [$HOME/.makeshift]" log >/dev/null
            [ ! -e "$HOME/.bashrc" ]
            printf '# Previous content' > "$HOME/.bashrc"
            root="$tmp/typed user's path"
            printf '%s\n\n' "$root" | script -qec 'sh install.sh' /dev/null >log
            verify_version
            grep -Fxq '# Previous content' "$HOME/.bashrc"
            cp "$HOME/.bashrc" original
            printf '%s\ny\n' "$root" | script -qec 'sh install.sh' /dev/null >log
            cmp original "$HOME/.bashrc"
            (
                . "$HOME/.bashrc"
                [ "$(command -v makeshift)" = "$root/bin/makeshift" ]
                once=$PATH
                . "$HOME/.bashrc"
                [ "$PATH" = "$once" ]
            )
            # script(1) itself needs a shell installed on the test host.
            printf '\ny\n' | script -qec 'SHELL=/bin/zsh sh install.sh' /dev/null >log
            grep -Fxq '# Makeshift2 PATH' "$HOME/.zshrc"

            # Exercise the Windows branch without touching a real user PATH.
            mkdir mock
            cat >mock/uname <<'MOCK'
#!/bin/sh
echo MINGW64_NT
MOCK
            cat >mock/cygpath <<'MOCK'
#!/bin/sh
case "$2" in
    /usr/bin) echo 'C:/Program Files/Git/usr/bin' ;;
    *) echo 'D:/My Tools/bin' ;;
esac
MOCK
            cat >mock/powershell.exe <<'MOCK'
#!/bin/sh
[ "$MAKESHIFT_BIN" = 'D:/My Tools/bin' ] || exit 1
cat >registration.ps1
MOCK
            chmod +x mock/*
            (
                export PATH="$tmp/mock:$PATH"
                printf '\nn\n' | script -qec 'sh install.sh' /dev/null >log
                [ ! -e registration.ps1 ]
                grep -Fq 'C:/Program Files/Git/usr/bin\bash.exe' "$launcher_file"
                grep -Fq '%*' "$launcher_file"
                grep -Fq 'exit /b %errorlevel%' "$launcher_file"
                printf '\ny\n' | script -qec 'sh install.sh' /dev/null >log
                grep -Fq 'CurrentUser' registration.ps1
                grep -Fq 'DoNotExpandEnvironmentNames' registration.ps1
                echo keep > "$launcher_file"
                expect_failure 'Unrecognised command'
                grep -Fxq keep "$launcher_file"
            )
        fi ;;
esac
git -C "$checkout" -c user.name=Tester -c user.email=test@example.org commit -qm local --allow-empty
before=$(git -C "$checkout" rev-parse HEAD)
commit_revision third
if MAKESHIFT_HOME="$HOME/.makeshift" sh install.sh </dev/null >log 2>&1; then
    cat log
    exit 1
fi
[ "$(git -C "$checkout" rev-parse HEAD)" = "$before" ]
[ "$(cat "$checkout/makeshift.mk")" = second ]

case "$(uname -s)" in
    Linux|Darwin)
        export MAKESHIFT_HOME="$tmp/development"
        cp install.sh source/
        sh source/install.sh --dev </dev/null >log
        root=$MAKESHIFT_HOME
        verify_version
        "$root/bin/makeshift" update >log
        grep -q 'Development link is live' log
        expect_failure 'linked checkout'
        [ "$(cat source/makeshift.mk)" = third ] ;;
esac
# A checkout installer works from another directory with no usable remote.
(
    export MAKESHIFT_HOME="$tmp/local copy" MAKESHIFT_REPOSITORY="$tmp/missing"
    export GIT_ALLOW_PROTOCOL=''
    cp install.sh source/
    mkdir -p 'source/modules/with space'
    echo new > 'source/modules/with space/new.mk'
    echo ignored > source/modules/private
    echo modules/private >> source/.git/info/exclude
    echo edited > source/makeshift.mk
    git -C source status --porcelain > before
    sh source/install.sh </dev/null >log
    copy=$MAKESHIFT_HOME/makeshift2
    [ ! -e "$copy/.git" ] && [ ! -L "$copy" ] || exit 1
    [ ! -e "$copy/modules/private" ]
    cmp source/makeshift.mk "$copy/makeshift.mk"
    cmp 'source/modules/with space/new.mk' "$copy/modules/with space/new.mk"
    [ "$("$MAKESHIFT_HOME/bin/makeshift" --version)" = "Makeshift2 $(git -C source rev-parse --short HEAD) (local copy)" ]
    git -C source status --porcelain > after
    cmp before after
    echo updated > source/makeshift.mk
    [ "$(cat "$copy/makeshift.mk")" = edited ]
    mv 'source/modules/with space/new.mk' source/modules/renamed.mk
    "$MAKESHIFT_HOME/bin/makeshift" update >log
    grep -q 'installation updated' log
    mv source moved
    if "$MAKESHIFT_HOME/bin/makeshift" update >log 2>&1; then exit 1; fi
    grep -q 'Missing Makeshift2 source' log
    mv moved source
    cmp source/makeshift.mk "$copy/makeshift.mk"
    [ ! -e "$copy/modules/with space/new.mk" ]
    cmp source/modules/renamed.mk "$copy/modules/renamed.mk"
    [ -z "$(find "$MAKESHIFT_HOME" -name '.install.*' -print)" ]
    echo preserve > "$copy/makeshift.mk"
    if sh source/install.sh </dev/null >log 2>&1; then exit 1; fi
    grep -q 'Local changes' log
    grep -qx preserve "$copy/makeshift.mk"
    if MAKESHIFT_HOME="$HOME/.makeshift" sh source/install.sh </dev/null >log 2>&1; then exit 1; fi
    grep -q 'not a local copy' log
    [ "$(git -C "$checkout" rev-parse HEAD)" = "$before" ]
)
printf 'Installer tests passed.\n'
