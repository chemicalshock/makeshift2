#!/bin/sh
# --------------------------------------------------------------------
# !\file install-products.sh
# !\brief Preflight staged files against a project-local ownership ledger.
# Copyright (c) 2026. Colin J.D. Stewart. All rights reserved
# --------------------------------------------------------------------
set -eu
export LC_ALL=C
fail() { printf 'Makeshift2: %s\n' "$*" >&2; exit 1; }
action=$1 stage=$2 prefix=$3 project=$4
shift 4
if [ "$action" = package ]; then
    archive=$stage
    stage=$(mktemp -d "${archive%/*}/.stage.XXXXXX")
    trap 'rm -rf "$stage"' EXIT
fi
case "$prefix" in /*) ;; *) fail 'PREFIX must be absolute' ;; esac
case "$stage" in ''|/*) ;; *) stage=$(pwd -P)/$stage ;; esac
root=${stage%/}${prefix%/}
root=${root:-/}
case "$root/" in */../*|*/./*|*'|'*|*[[:cntrl:]]*|*\\*) fail "Unsafe installation path $root" ;; esac
# Reject redirected directories before writing files or reading ownership data.
check_path() {
    part=$1
    while [ -n "$part" ]; do
        [ ! -L "$part" ] || fail "Linked installation path $part"
        case "$part" in */*) part=${part%/*} ;; *) break ;; esac
    done
}
check_path "$root"
key=$(printf '%s' "$root" | cksum | awk '{print $1}')
state=build/install/$project-$key
legacy=bld/install/$project-$key
if [ "$action" != package ] && [ -d "$legacy" ]; then
    check_path "$legacy"
    check_path "$state"
    [ ! -e "$state" ] || fail "Conflicting installation records at $legacy and $state"
    [ ! -e "$legacy/.lock" ] || fail "Check for another installation or a stale lock at $legacy/.lock"
    mkdir -p build/install
    mv "$legacy" "$state"
    rmdir bld/install bld 2>/dev/null || :
fi
if [ "$action" = package ]; then
    state=$stage/ledger
    root=$stage/files
    mkdir "$root"
fi
check_path "$state"
if [ "$action" = uninstall ] && [ ! -d "$state" ]; then fail "No installation recorded for $root"; fi
mkdir -p "$state"
work=$state/.lock
mkdir "$work" || fail "Check for another installation or a stale lock at $work"
if [ "$action" != package ]; then trap 'rm -rf "$work"' EXIT; fi
trap 'exit 1' HUP INT TERM
: > "$work/plan"
: > "$work/old"
: > "$work/units"
add() {
    [ "$1" != - ] || return 0
    [ -f "$1" ] && [ ! -L "$1" ] || fail "Invalid installation input $1"
    printf '%s|%s|%s\n' "$unit" "$2" "$1" >> "$work/plan"
}
while [ "$#" -gt 0 ]; do
    unit=$1
    shift
    manifest=$state/$unit.list
    check_path "$manifest"
    printf '%s\n' "$unit" >> "$work/units"
    if [ -f "$manifest" ]; then
        [ "$(head -n 1 "$manifest")" = "$root" ] || fail "Installation path mismatch for $unit"
        tail -n +2 "$manifest" | while IFS='|' read -r dest sum; do
            case "$dest" in bin/*|lib/*|include/"$unit"/*) ;; *) fail 'Invalid installation record' ;; esac
            case "/$dest/" in */../*|*/./*|*//*|*\\*) fail 'Unsafe installation record' ;; esac
            file=$root/$dest
            check_path "$file"
            if [ -e "$file" ]; then
                [ -f "$file" ] && [ "$(cksum < "$file")" = "$sum" ] || fail "Modified installed file $file"
            fi
            printf '%s|%s|%s\n' "$unit" "$dest" "$sum"
        done >> "$work/old"
    elif [ "$action" = uninstall ]; then
        fail "No installation recorded for $unit at $root"
    fi
    if [ "$action" != uninstall ]; then
        inc=$1
        add "$2" "bin/${2##*/}"
        add "$3" "lib/${3##*/}"
        add "$4" "lib/${4##*/}"
        shift 4
        if [ "$inc" != - ] && [ -d "$inc" ]; then
            if [ -d "$inc/$unit" ]; then inc=$inc/$unit; fi
            find "$inc" -type f -print > "$work/headers"
            while IFS= read -r header; do
                case "$header" in "$inc"/*) ;; *) fail 'Unsupported header path' ;; esac
                case "$header" in *'|'*|*[[:cntrl:]]*|*\\*) fail 'Unsupported header path' ;; esac
                add "$header" "include/$unit/${header#"$inc"/}"
            done < "$work/headers"
        fi
    fi
done
awk -F'|' 'seen[tolower($2)]++ {exit 1}' "$work/plan" || fail 'Duplicate install destination'
contains() {
    DEST="$dest" awk -F'|' -v u="$unit" '":"$1==":"u && $2==ENVIRON["DEST"] {found=1} END {exit !found}' "$1"
}
while IFS='|' read -r unit dest src; do
    file=$root/$dest
    check_path "$file"
    if [ -e "$file" ]; then
        contains "$work/old" || fail "Unmanaged installation file $file"
    fi
    parent=${file%/*}
    while [ -n "$parent" ] && [ ! -e "$parent" ]; do parent=${parent%/*}; done
    [ -z "$parent" ] || [ -d "$parent" ] || fail "Invalid directory $parent"
done < "$work/plan"

# Keep the ledger current after every successful copy, even on a partial install.
while IFS='|' read -r unit dest sum; do
    if ! contains "$work/plan"; then
        rm -f "$root/$dest"
        printf '  Remove   %s\n' "$root/$dest"
    fi
done < "$work/old"
while IFS= read -r unit; do
    manifest=$state/$unit.list
    if [ "$action" = uninstall ]; then
        rm -f "$manifest"
        continue
    fi
    printf '%s\n' "$root" > "$work/list"
    awk -F'|' -v u="$unit" 'FILENAME==ARGV[1] {if (":"$1==":"u) keep[$2]=1; next}
        ":"$1==":"u && ($2 in keep) {print $2 "|" $3}' "$work/plan" "$work/old" >> "$work/list"
    mv "$work/list" "$manifest"
done < "$work/units"
while IFS='|' read -r unit dest src; do
    file=$root/$dest
    manifest=$state/$unit.list
    mkdir -p "${file%/*}"
    if ! cmp -s "$src" "$file"; then
        tmp=$(mktemp "$file.XXXXXX")
        cp -p "$src" "$tmp" && mv "$tmp" "$file" || { rm -f "$tmp"; exit 1; }
        printf '  Install  %s\n' "$file"
    fi
    DEST="$dest" awk -F'|' 'NR==1 || $1!=ENVIRON["DEST"]' "$manifest" > "$work/list"
    printf '%s|%s\n' "$dest" "$(cksum < "$file")" >> "$work/list"
    mv "$work/list" "$manifest"
done < "$work/plan"
if [ "$action" = package ]; then
    tar -czf "$stage/package.tar.gz" -C "$root" .
    [ ! -d "$archive" ] && [ ! -L "$archive" ] || fail "Invalid archive path $archive"
    mv "$stage/package.tar.gz" "$archive"
    printf '  Package  %s\n' "$archive"
fi
