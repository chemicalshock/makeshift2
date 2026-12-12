#!/bin/sh
# --------------------------------------------------------------------
# !\file build.sh
# !\brief Portable filesystem operations for the GNU Make build graph.
# Copyright (c) 2026. Colin J.D. Stewart. All rights reserved
# --------------------------------------------------------------------
set -eu
export LC_ALL=C
fail() { printf 'Makeshift2: %s\n' "$*" >&2; exit 1; }
valid_path() {
    case "$1" in ''|[!A-Za-z0-9]*|*[!A-Za-z0-9_./+-]*|*/|*//*) return 1 ;; esac
    case "/$1/" in */../*|*/./*|*/.git/*) return 1 ;; esac
}
check_tree() {
    valid_path "$1" || fail "Unsafe output path $1"
    part=$1
    while [ -n "$part" ]; do
        [ ! -L "$part" ] || fail "Refusing linked output directory $part"
        case "$part" in */*) part=${part%/*} ;; *) break ;; esac
    done
}
case "$1" in
    validate)
        valid_path "$3" || exit 1
        if [ "$2" = name ]; then case "$3" in */*) exit 1 ;; esac; fi ;;
    sources|tests)
        if [ "$1" = tests ]; then set -- "$2"; else set -- "$2/lib" "$2/bin"; fi
        for dir do
            [ -d "$dir" ] || continue
            find "$dir" -type f \( -name '*.c' -o -name '*.cpp' \) -print
        done | awk '/[^A-Za-z0-9_.+\/-]/ {print "INVALID"; exit} {print}' ;;
    prepare|clean)
        out=$2
        check_tree "$out"
        marker=$out/.makeshift-output
        if [ -e "$out" ]; then
            [ -f "$marker" ] && [ ! -L "$marker" ] && [ "$(cat "$marker")" = "$out" ] ||
                fail "Unrecognised output directory $out"
        elif [ "$1" = clean ]; then
            exit 0
        else
            mkdir -p "$out"
            printf '%s\n' "$out" > "$marker"
        fi
        if [ "$1" = clean ]; then
            sh "$(dirname "$0")/includes.sh" clean "$out"
            rm -rf "$out"
        fi ;;
    signature)
        file=$2
        [ ! -L "$file" ] || fail "Linked signature $file"
        if [ -f "$file" ] && printf '%s\n' "$3" | cmp -s - "$file"; then exit 0; fi
        tmp=$(mktemp "$file.XXXXXX")
        trap 'rm -f "$tmp"' EXIT
        printf '%s\n' "$3" > "$tmp"
        mv "$tmp" "$file" ;;
    *) fail "Unknown operation $1" ;;
esac
