#!/bin/sh
# --------------------------------------------------------------------
# !\file includes.sh
# !\brief Build a private include namespace without changing any source tree.
# Copyright (c) 2026. Colin J.D. Stewart. All rights reserved
# --------------------------------------------------------------------
set -eu
export LC_ALL=C
tools=$(CDPATH= cd -P "$(dirname "$0")" && pwd -P)
. "$tools/deps/windows.sh"
. "$tools/deps/links.sh"
fail() { printf 'Makeshift2: %s\n' "$*" >&2; exit 1; }
action=$1
out=$2
shift 2
kind=symlink
case "$(uname -s)" in MINGW*|MSYS*) kind=junction ;; esac
map=$out/.headers
base=$out/headers
[ ! -L "$base" ] && [ ! -L "$map" ] || fail "Linked header output in $out"
plan=$(mktemp "$out/.inc.XXXXXX")
trap 'rm -f "$plan"' EXIT

add_include() {
    [ -d "$2" ] || return 0
    source=$(CDPATH= cd -P "$2" && pwd -P)
    case "$source" in *'|'*|*[[:cntrl:]]*) fail 'Unsupported include path' ;; esac
    printf '%s|%s\n' "$1" "$source" >> "$plan"
}
if [ "$action" = prepare ]; then
    if [ -f .deps ]; then
        while IFS='|' read -r alias dir; do
            case "$alias" in ''|*[!A-Za-z0-9_.-]*|.*) fail 'Invalid dependency alias' ;; esac
            include=$dir/src/inc
            if [ -d "$include/$alias" ]; then include=$include/$alias; fi
            add_include "project/$alias" "$include"
            for package in "$dir"/packages/*; do
                [ -d "$package/src/inc" ] || continue
                unit=${package##*/}
                case "$unit" in *[!A-Za-z0-9_.-]*) fail "Unsupported package name $unit" ;; esac
                add_include "packages/$alias/$unit" "$package/src/inc"
            done
        done < build/deps/resolved.paths
    fi
    while [ "$#" -gt 0 ]; do
        add_include "internal/$1" "$2"
        shift 2
    done
fi

check_key() {
    case "$key" in
        project/*|packages/*/*|internal/*) ;;
        *) fail "Bad include key $key" ;;
    esac
    case "/$key/" in */../*|*/./*|*//*) fail 'Unsafe include key' ;; esac
    link=$base/$key
    parent=${link%/*}
    while [ "$parent" != "$base" ]; do
        [ ! -L "$parent" ] || fail "Unsafe directory $parent"
        parent=${parent%/*}
    done
}

old_map=/dev/null
if [ -f "$map" ]; then old_map=$map; fi
while IFS='|' read -r key target; do
    check_key
    if [ -e "$link" ] || [ -L "$link" ]; then
        owned_link "$kind" "$link" "$target" || fail "Changed header link $link"
        if ! grep -Fxq "$key|$target" "$plan"; then owned_link "$kind" "$link" "$target" remove; fi
    fi
done < "$old_map"
if [ "$action" = clean ]; then exit 0; fi
while IFS='|' read -r key target; do
    check_key
    if [ -e "$link" ] || [ -L "$link" ]; then
        owned_link "$kind" "$link" "$target" || fail "Conflicting header link $link"
        continue
    fi
    mkdir -p "${link%/*}"
    if [ "$kind" = junction ]; then windows_link "$target" "$link" >/dev/null
    else ln -s "$target" "$link"
    fi
done < "$plan"
if ! cmp -s "$plan" "$map"; then mv "$plan" "$map"; fi
