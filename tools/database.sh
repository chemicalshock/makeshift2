#!/bin/sh
# --------------------------------------------------------------------
# !\file database.sh
# !\brief Write JSON as data without evaluating compiler commands.
# Copyright (c) 2026. Colin J.D. Stewart. All rights reserved
# --------------------------------------------------------------------
set -eu
export LC_ALL=C
action=$1 file=$2
shift 2
[ ! -L "$file" ] && { [ ! -e "$file" ] || [ -f "$file" ]; } || exit 1
tmp=$(mktemp "$file.XXXXXX")
trap 'rm -f "$tmp"' EXIT
if [ "$action" = record ]; then
    DIRECTORY=$(pwd -P) SOURCE=$1 COMMAND=$2 OUTPUT=${file%.json} awk '
    function quote(s,   i,c,r) {
        r="\""
        for (i=1;i<=length(s);i++) {
            c=substr(s,i,1)
            if (c=="\\" || c=="\"") r=r "\\"
            if (c in escape) c=escape[c]
            r=r c
        }
        return r "\""
    }
    BEGIN {
        for (i=1;i<32;i++) escape[sprintf("%c",i)]=sprintf("\\u%04x",i)
        printf "{\"directory\":%s,\"file\":%s,\"output\":%s,\"command\":%s}", quote(ENVIRON["DIRECTORY"]), quote(ENVIRON["SOURCE"]), quote(ENVIRON["OUTPUT"]), quote(ENVIRON["COMMAND"])
    }' > "$tmp"
else
    {
        printf '[\n'
        separator=
        for entry do
            printf '%s' "$separator"
            cat "$entry"
            separator=,
        done
        printf '\n]\n'
    } > "$tmp"
fi
if ! cmp -s "$tmp" "$file"; then mv "$tmp" "$file"; fi
