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
# Only the work directory carries an ownership marker. Keep published products
# separate and never recursively delete an unmarked product directory.
products() {
    dest=$1
    check_tree "$dest"
    check_tree "$dest/bin"
    check_tree "$dest/lib"
    record=$out/.products
    if [ -e "$dest" ] || [ -e "$record" ] || [ -L "$record" ]; then
        [ -f "$record" ] && [ ! -L "$record" ] && [ "$(cat "$record")" = "$dest" ] ||
            fail "Unrecognised output directory $dest"
    fi
    if [ "$action" = prepare ]; then
        if [ ! -e "$record" ]; then
            (set -C; printf '%s\n' "$dest" > "$record")
        fi
        return
    fi
    [ -d "$dest" ] || return 0
    unit=${dest##*/}
    for kind in exe static shared; do
        [ -f "$out/.$kind.inputs" ] || continue
        case "$kind" in
            exe) set -- "$dest/bin/$unit" "$dest/bin/$unit.exe" ;;
            static) set -- "$dest/lib/lib$unit.a" ;;
            shared) set -- "$dest/lib/lib$unit.so" "$dest/lib/lib$unit.dylib" "$dest/lib/lib$unit.dll" ;;
        esac
        for file do
            if [ -f "$file" ] && [ ! -L "$file" ]; then
                unlink "$file"
            fi
        done
    done
    rmdir "$dest/bin" "$dest/lib" "$dest" 2>/dev/null || :
}
# Stop at the old work root or the first non-empty directory.
prune_legacy_parents() {
    parent=${1%/*}
    while rmdir "$parent" 2>/dev/null; do
        case "$parent" in
            bld|packages/*/bld) break ;;
            */*) parent=${parent%/*} ;;
            *) break ;;
        esac
    done
}
case "$1" in
    clean-archives)
        sh "$0" clean "$2"
        if [ -f "$3/.makeshift-output" ]; then
            sh "$0" clean "$3"
            prune_legacy_parents "$3"
        fi ;;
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
        action=$1
        out=$2
        check_tree "$out"
        # Earlier builds recorded product ownership beside the old objects.
        if [ "$action" = clean ] && [ "$#" = 4 ]; then
            if [ ! -e "$out/.products" ] && [ -f "$4/.products" ]; then
                sh "$0" clean "$4" "$3"
                prune_legacy_parents "$4"
                set -- clean "$out"
            else
                set -- clean "$out" "$3"
            fi
        fi
        if [ "$#" = 3 ]; then
            check_tree "$3"
            # Older versions kept both products and work under the same marker.
            if [ -f "$3/.makeshift-output" ]; then
                [ "$action" = clean ] || fail "Run make clean to migrate the old output directory $3"
                sh "$0" clean "$3"
            fi
        fi
        marker=$out/.makeshift-output
        if [ -e "$out" ]; then
            [ -f "$marker" ] && [ ! -L "$marker" ] && [ "$(cat "$marker")" = "$out" ] ||
                fail "Unrecognised output directory $out"
        elif [ "$1" = clean ]; then
            if [ "$#" = 3 ]; then products "$3"; fi
            exit 0
        else
            mkdir -p "$out"
            printf '%s\n' "$out" > "$marker"
        fi
        if [ "$#" = 3 ]; then products "$3"; fi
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
