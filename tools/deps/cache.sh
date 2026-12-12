#!/bin/sh
# --------------------------------------------------------------------
# !\file cache.sh
# !\brief Inspect the shared dependency cache without fetching or repairing it.
# Copyright (c) 2026. Colin J.D. Stewart. All rights reserved
# --------------------------------------------------------------------
set -eu
export LC_ALL=C GIT_OPTIONAL_LOCKS=0 GIT_ALLOW_PROTOCOL='' GIT_NO_LAZY_FETCH=1 GIT_TERMINAL_PROMPT=0
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_COMMON_DIR
tools=$(CDPATH= cd -P "$(dirname "$0")" && pwd -P)
. "$tools/config.sh"
. "$tools/git.sh"

usage() { printf 'Usage: makeshift deps cache list|verify [--cache DIR]\n'; }
case ${1:-help} in
    list|verify) action=$1; shift ;;
    help|-h|--help) usage; exit 0 ;;
    *) usage >&2; exit 2 ;;
esac
root=$(read_manifest cache /dev/null)
root=${root:-${MAKESHIFT_HOME:-$HOME/.makeshift}/cache}
case "$root" in '~') root=$HOME ;; '~/'*) root=$HOME/${root#??} ;; esac
if [ "$#" -gt 0 ]; then
    [ "$#" -eq 2 ] && [ "$1" = --cache ] && [ -n "$2" ] || { usage >&2; exit 2; }
    root=$2
fi
if [ ! -e "$root" ] && [ ! -L "$root" ]; then
    printf 'Empty cache at %s\n' "$root"
    exit 0
fi
[ -d "$root" ] && [ ! -L "$root" ] || { printf 'Invalid cache root %s\n' "$root" >&2; exit 1; }
root=$(CDPATH= cd -P "$root" && pwd -P)

# The remote URL is used only for identity checks and never printed.
identity_matches() {
    remote=$(safe_git -C "$1" config --local --get remote.origin.url 2>/dev/null) || return 1
    [ -n "$remote" ] && [ "$(printf '%s' "$remote" | git -C / hash-object --stdin)" = "$key" ]
}
valid_id() {
    case "$1" in ''|*[!0-9a-f]*) return 1 ;; esac
    [ "${#1}" = 40 ] || [ "${#1}" = 64 ]
}
report() {
    printf '%s\t%s\t%s\n' "$type" "$1" "$entry"
    case "$1" in ok|present) ;; *) failed=1 ;; esac
}
verify_entry() {
    if [ ! -d "$entry" ] || [ -L "$entry" ] || ! valid_id "$key"; then report invalid-entry; return; fi
    if [ "$action" = list ]; then report present; return; fi
    if [ "$type" = repository ]; then
        if [ "$entry" != "$root/repositories/$key.git" ] || [ ! -f "$entry/HEAD" ] ||
           [ "$(safe_git -C "$entry" rev-parse --is-bare-repository 2>/dev/null)" != true ]; then
            report invalid-repository; return
        fi
    else
        revision=${entry##*/}
        revision=${revision%-recursive}
        if ! valid_id "$revision" || [ ! -d "$entry/.git" ] || [ -L "$entry/.git" ]; then
            report invalid-checkout; return
        fi
        bare=$root/repositories/$key.git
        if [ ! -d "$bare" ] || [ -L "$bare" ] ||
           ! safe_git -C "$bare" cat-file -e "$revision^{commit}" 2>/dev/null; then
            report missing-object; return
        fi
        if [ "$(safe_git -C "$entry" rev-parse --verify HEAD 2>/dev/null)" != "$revision" ] ||
           safe_git -C "$entry" symbolic-ref -q HEAD >/dev/null; then
            report wrong-revision; return
        fi
        if [ "$type" = recursive ] && ! submodules_ready "$entry"; then report submodule-mismatch; return; fi
        changes=$(safe_git -C "$entry" status --porcelain --ignore-submodules=none) || { report invalid-checkout; return; }
        if [ -n "$changes" ]; then report dirty; return; fi
    fi
    if ! identity_matches "$entry"; then report wrong-origin; return; fi
    if ! safe_git -C "$entry" fsck --full --no-dangling >/dev/null 2>&1; then report corrupt; return; fi
    report ok
}

failed=0
printf 'TYPE\tSTATUS\tPATH\n'
for dir in "$root/repositories" "$root/checkouts"; do
    if [ -L "$dir" ] || { [ -e "$dir" ] && [ ! -d "$dir" ]; }; then
        printf 'Unsafe cache directory %s\n' "$dir" >&2
        exit 1
    fi
done
type=repository
for entry in "$root"/repositories/*; do
    [ -e "$entry" ] || [ -L "$entry" ] || continue
    key=${entry##*/}
    key=${key%.git}
    verify_entry
done
for group in "$root"/checkouts/*; do
    [ -e "$group" ] || [ -L "$group" ] || continue
    key=${group##*/}
    if [ ! -d "$group" ] || [ -L "$group" ] || ! valid_id "$key"; then
        type=checkouts; entry=$group; report invalid-entry; continue
    fi
    for entry in "$group"/*; do
        [ -e "$entry" ] || [ -L "$entry" ] || continue
        case "$entry" in *-recursive) type=recursive ;; *) type=checkout ;; esac
        verify_entry
    done
done
exit "$failed"
