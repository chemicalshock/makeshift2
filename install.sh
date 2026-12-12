#!/bin/sh
# --------------------------------------------------------------------
#
# !\file install.sh
# !\brief Install or update Makeshift2 for the current user.
# !\author Colin J.D. Stewart
#
# --------------------------------------------------------------------
#             Copyright (c) 2026. Colin J.D. Stewart
#                     All rights reserved
# --------------------------------------------------------------------
set -eu

fail() {
    printf 'install.sh: %s\n' "$*" >&2
    exit 1
}

show_logo() {
    cat <<'LOGO'

 __  __       _              _     _  __ _   ____
|  \/  | __ _| | _____  ___ | |__ (_)/ _| |_|___ \
| |\/| |/ _` | |/ / _ \/ __|| '_ \| | |_| __| __) |
| |  | | (_| |   <  __/\__ \| | | | |  _| |_ / __/
|_|  |_|\__,_|_|\_\___||___/|_| |_|_|_|  \__|_____|

LOGO
}

choose_home() {
    root=${MAKESHIFT_HOME:-${HOME:?Set HOME or MAKESHIFT_HOME}/.makeshift}
    if [ "$mode" != update ] && [ -t 0 ]; then
        printf 'Makeshift home directory [%s]: ' "$root"
        IFS= read -r answer || fail 'Installation cancelled.'
        root=${answer:-$root}
    fi
    case "$root" in
        /*) ;;
        [a-zA-Z]:[\\/]*)
            command -v cygpath >/dev/null || fail 'Use an absolute POSIX path.'
            root=$(cygpath -u "$root") ;;
        *) fail 'Enter an absolute directory path.' ;;
    esac
    case "$root" in
        *:*|*'
'*) fail 'The directory cannot contain a colon or newline in the shell PATH.' ;;
    esac
    checkout=$root/makeshift2
    launcher=$root/bin/makeshift
}

check_launcher() {
    [ ! -L "$root/bin" ] || fail "Refusing linked directory $root/bin"
    check_command "$launcher" '# Makeshift2 managed launcher'
    if [ "$windows" = yes ]; then
        check_command "$launcher.cmd" 'rem Makeshift2 managed launcher'
    fi
}

check_command() {
    [ ! -L "$1" ] || fail "Refusing linked command $1"
    if [ -e "$1" ]; then
        [ -f "$1" ] && [ "$(sed -n '2p' "$1" | tr -d '\r')" = "$2" ] ||
            fail "Unrecognised command at $1"
    fi
}

# Compare the installed files before replacing a previous local copy.
local_manifest() (
    cd "$1"
    special=$(find . ! -type d ! -type f -print)
    [ -z "$special" ] || fail "Unexpected links or special files in $1"
    find . -type f ! -path './.makeshift-local' -exec cksum {} + > "$work/checksums"
    LC_ALL=C sort "$work/checksums"
)

install_local() {
    destination=$(CDPATH= cd -P "$root" && pwd -P)
    case "$destination/" in
        "$source_dir/"|"$source_dir/bin/"*|"$source_dir/tools/"*|"$source_dir/core/"*|\
        "$source_dir/modules/"*|"$source_dir/platforms/"*|"$source_dir/toolchains/"*)
            fail 'Choose a Makeshift home outside the source files.' ;;
    esac
    if [ -e "$checkout" ]; then
        [ -f "$checkout/.makeshift-local" ] && [ ! -e "$checkout/.git" ] ||
            fail "Existing installation is not a local copy. Choose another Makeshift home."
    fi

    work=$(mktemp -d "$root/.install.XXXXXX")
    trap 'if [ ! -d "$work/previous" ]; then rm -rf "$work"; fi' EXIT
    if [ -e "$checkout" ]; then
        local_manifest "$checkout" > "$work/current"
        cmp -s "$work/current" "$checkout/.makeshift-local" ||
            fail "Local changes in $checkout. Resolve them before updating."
    fi

    printf 'Copying Makeshift2 from %s to %s\n' "$source_dir" "$checkout"
    stage=$work/new
    mkdir "$stage"
    # Use working files, including new modules, excluding ignored untracked files.
    git -C "$source_dir" ls-files -z --cached --others --exclude-standard -- \
        makeshift.mk LICENSE.md README.md bin core modules platforms toolchains tools > "$work/files"
    xargs -0 sh -ec '
        cd "$1"
        target=$2
        shift 2
        for file do
            if [ -L "$file" ]; then
                printf "Cannot install linked source %s\n" "$file" >&2
                exit 1
            fi
            [ -f "$file" ] || continue
            mkdir -p "$target/$(dirname "$file")"
            cp -p "$file" "$target/$file"
        done
    ' sh "$source_dir" "$stage" < "$work/files"
    [ -f "$stage/tools/makeshift.sh" ] && [ -f "$stage/makeshift.mk" ] ||
        fail 'Missing local Makeshift2 files.'
    revision=$(git -C "$source_dir" rev-parse --short HEAD)
    printf '%s\n' "$source_dir" > "$stage/.makeshift-source"
    printf '%s (local copy)\n' "$revision" > "$stage/.makeshift-version"
    local_manifest "$stage" > "$stage/.makeshift-local"
    if [ -e "$checkout" ]; then
        mv "$checkout" "$work/previous"
    fi
    if ! mv "$stage" "$checkout"; then
        if [ -d "$work/previous" ]; then
            mv "$work/previous" "$checkout" || fail "Recover the previous copy from $work/previous"
        fi
        fail "Cannot install local copy in $checkout"
    fi
    rm -rf "$work"
    trap - EXIT
}

install_checkout() {
    source_dir=$(CDPATH= cd -P "$(dirname "$0")" && pwd -P)
    if [ "$mode" = update ]; then
        if [ -L "$checkout" ]; then
            [ "$source_dir" -ef "$checkout" ] || fail "Different link at $checkout"
            printf 'Development link is live. Refreshing the launcher only.\n'
            return
        fi
        if [ -f "$checkout/.makeshift-local" ]; then
            [ "$(cat "$checkout/.makeshift-source")" = "$source_dir" ] ||
                fail 'Run makeshift update using the installed launcher.'
            install_local
            return
        fi
        [ -d "$checkout/.git" ] || fail "Missing installation at $checkout"
        repository=$(git -C "$checkout" config --local --get makeshift.installOrigin || printf '%s' "$repository")
        update_git
        return
    fi
    if [ "$mode" = dev ]; then
        [ -f "$source_dir/makeshift.mk" ] || fail 'Run --dev from the Makeshift2 checkout.'
        if [ -L "$checkout" ]; then
            [ "$(readlink "$checkout")" = "$source_dir" ] || fail "Different link at $checkout"
        else
            [ ! -e "$checkout" ] || fail "Directory already exists at $checkout"
            case "$(uname -s)" in
                MINGW*|MSYS*) fail 'Development links are not yet supported on Windows.' ;;
            esac
            ln -s "$source_dir" "$checkout"
        fi
        printf 'Using development checkout %s\n' "$source_dir"
        return
    fi

    [ ! -L "$checkout" ] || fail "Refusing to update a linked checkout at $checkout"
    if [ -f "$source_dir/makeshift.mk" ] && [ -e "$source_dir/.git" ]; then
        [ -f "$source_dir/tools/makeshift.sh" ] || fail 'Missing local tools/makeshift.sh.'
        if [ "$source_dir" -ef "$checkout" ]; then
            printf 'Using existing checkout %s\n' "$source_dir"
        else
            install_local
        fi
        return
    fi
    if [ -f "$checkout/.makeshift-local" ]; then
        fail 'Update this local copy by running install.sh from the original source checkout.'
    fi
    if [ ! -e "$checkout" ]; then
        printf 'Installing Makeshift2 in %s\n' "$checkout"
        git clone -- "$repository" "$checkout"
        git -C "$checkout" config --local makeshift.installOrigin "$repository"
        return
    fi
    update_git
}

update_git() {
    [ -d "$checkout/.git" ] && [ ! -L "$checkout/.git" ] &&
        [ -f "$checkout/makeshift.mk" ] || fail "Unrecognised checkout at $checkout"
    origin=$(git -C "$checkout" config --get remote.origin.url) || fail 'Missing origin.'
    [ "$origin" = "$repository" ] || fail 'Unexpected origin. Check MAKESHIFT_REPOSITORY.'
    branch=$(git -C "$checkout" symbolic-ref --quiet --short HEAD) || fail 'Detached HEAD. Switch back to the installed branch.'
    upstream=$(git -C "$checkout" rev-parse --symbolic-full-name '@{upstream}') ||
        fail 'The installed branch has no upstream.'
    [ "$upstream" = "refs/remotes/origin/$branch" ] || fail 'Unexpected upstream branch.'
    changes=$(git -C "$checkout" status --porcelain)
    [ -z "$changes" ] || fail "Local changes in $checkout. Resolve them before updating."
    printf 'Updating Makeshift2 in %s\n' "$checkout"
    git -C "$checkout" pull --ff-only --no-rebase origin "refs/heads/$branch"
}

install_launcher() {
    temporary=$(mktemp "$root/bin/.makeshift.XXXXXX")
    trap 'rm -f "$temporary"' EXIT
    cp "$checkout/tools/makeshift.sh" "$temporary"
    chmod 755 "$temporary"
    mv -f "$temporary" "$launcher"
    trap - EXIT
}

install_windows_launcher() {
    # Use the same Bash and Git as the installer, even outside Git Bash.
    bash_bin=$(cygpath -aw /usr/bin)
    git_bin=$(cygpath -aw "$(dirname "$(command -v git)")")
    case "$bash_bin$git_bin" in
        *%*|*';'*) fail 'Unsupported Bash or Git directory for a Windows command.' ;;
    esac
    temporary=$(mktemp "$root/bin/.makeshift.XXXXXX")
    trap 'rm -f "$temporary"' EXIT
    printf '%s\r\n' '@echo off' 'rem Makeshift2 managed launcher' \
        'setlocal DisableDelayedExpansion' \
        "set \"PATH=$bash_bin;$git_bin;%PATH%\"" \
        'set "launcher=%~dp0makeshift"' \
        "\"$bash_bin\\bash.exe\" --noprofile --norc \"%launcher:\=/%\" %*" \
        'exit /b %errorlevel%' > "$temporary"
    mv -f "$temporary" "$launcher.cmd"
    trap - EXIT
}

register_windows_path() {
    native_bin=$(cygpath -aw "$root/bin")
    case "$native_bin" in
        *';'*|*%*) fail 'The Windows PATH entry cannot contain semicolons or percent signs.' ;;
    esac
    # Keep unexpanded entries such as %USERPROFILE% and the original registry type.
    MAKESHIFT_BIN="$native_bin" powershell.exe -NoProfile -NonInteractive \
        -Command '& ([scriptblock]::Create([Console]::In.ReadToEnd()))' <<'POWERSHELL'
        $ErrorActionPreference = "Stop"
        $key = [Microsoft.Win32.Registry]::CurrentUser.CreateSubKey("Environment")
        try {
            $raw = $key.GetValue("Path", $null, "DoNotExpandEnvironmentNames")
            $kind = if ($null -eq $raw) { "ExpandString" } else { $key.GetValueKind("Path") }
            if ([string]$kind -notin "String","ExpandString") { throw "Unsupported user Path type" }
            $bin = $env:MAKESHIFT_BIN
            foreach ($entry in ([string]$raw -split ";")) {
                if ([Environment]::ExpandEnvironmentVariables($entry).TrimEnd("\") -eq $bin) { exit 0 }
            }
            $value = if ($raw) { "$raw;$bin" } else { $bin }
            $key.SetValue("Path", $value, $kind)
        } finally { $key.Dispose() }
        Add-Type -Namespace Makeshift -Name Shell -MemberDefinition @"
[System.Runtime.InteropServices.DllImport("user32.dll", CharSet=System.Runtime.InteropServices.CharSet.Unicode)]
public static extern IntPtr SendMessageTimeout(IntPtr window, uint message, UIntPtr param,
    string name, uint flags, uint timeout, out UIntPtr result);
"@
        $result = [UIntPtr]::Zero
        [void][Makeshift.Shell]::SendMessageTimeout([IntPtr]65535,26,[UIntPtr]::Zero,"Environment",2,2000,[ref]$result)
POWERSHELL
    printf 'Windows user PATH includes %s. Open a new terminal.\n' "$native_bin"
}

choose_profile() {
    case ${SHELL##*/} in
        zsh) profile=${ZDOTDIR:-$HOME}/.zshrc ;;
        bash)
            profile=$HOME/.bashrc
            if [ "$host" = Darwin ]; then
                profile=$HOME/.bash_profile
                for candidate in "$HOME/.bash_profile" "$HOME/.bash_login" "$HOME/.profile"; do
                    if [ -f "$candidate" ]; then profile=$candidate; break; fi
                done
            fi ;;
        sh|dash|ksh) profile=$HOME/.profile ;;
        *) return 1 ;;
    esac
}

register_shell_path() {
    if [ -L "$profile" ] || { [ -e "$profile" ] && [ ! -f "$profile" ]; }; then
        printf 'Skipping linked or non-regular file %s. Configure PATH manually.\n' "$profile"
        return
    fi
    if [ -f "$profile" ] && grep -Fxq '# Makeshift2 PATH' "$profile"; then
        printf 'Existing Makeshift2 settings in %s left unchanged.\n' "$profile"
        return
    fi
    {
        printf '\n# Makeshift2 PATH\n'
        printf "export MAKESHIFT_HOME='%s'\n" "$quoted"
        cat <<'SETTINGS'
case ":$PATH:" in
    *":$MAKESHIFT_HOME/bin:"*) ;;
    *) export PATH="$MAKESHIFT_HOME/bin:$PATH" ;;
esac
SETTINGS
    } >> "$profile"
    printf 'Updated %s. Open a new shell to use makeshift.\n' "$profile"
}

offer_path() {
    [ -t 0 ] || return 0
    if [ "$windows" = yes ]; then
        printf 'Add Makeshift to your Windows user PATH? [Y/n] '
    else
        SHELL=${SHELL:-/bin/sh}
        choose_profile || return 0
        printf 'Add Makeshift to your PATH in %s? [Y/n] ' "$profile"
    fi
    IFS= read -r answer || return 0
    case "$answer" in
        ''|y|Y|[Yy][Ee][Ss])
            if [ "$windows" = yes ]; then register_windows_path
            else register_shell_path
            fi ;;
    esac
}

main() {
    show_logo
    mode=install
    [ "$#" -le 1 ] || fail 'Usage: sh install.sh [--dev]'
    case ${1:-} in
        --dev) mode=dev ;;
        --update) mode=update ;;
        -h|--help) printf 'Usage: sh install.sh [--dev]\n'; return ;;
        '') ;;
        *) fail 'Usage: sh install.sh [--dev]' ;;
    esac
    command -v git >/dev/null || fail 'Install Git first.'
    unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_COMMON_DIR
    repository=${MAKESHIFT_REPOSITORY:-ssh://git@git.local/colin/makeshift2.git}
    host=$(uname -s)
    windows=no
    case "$host" in MINGW*|MSYS*) windows=yes ;; esac
    choose_home
    check_launcher
    mkdir -p "$root/bin"
    install_checkout
    [ -f "$checkout/makeshift.mk" ] || fail 'The repository lacks makeshift.mk.'
    install_launcher
    if [ "$windows" = yes ]; then install_windows_launcher; fi
    if [ "$mode" = update ]; then
        printf 'Makeshift2 installation updated.\n'
        return
    fi
    printf '\nInstalled %s\n' "$launcher"
    quoted=$(printf '%s' "$root" | sed "s/'/'\\\\''/g")
    offer_path
    printf 'To use Makeshift in this shell, run:\n\n'
    printf "export MAKESHIFT_HOME='%s'\n" "$quoted"
    printf '%s\n' 'export PATH="$MAKESHIFT_HOME/bin:$PATH"' ' ' 'Check with: makeshift --version'
}

main "$@"
