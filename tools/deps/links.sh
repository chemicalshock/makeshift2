# --------------------------------------------------------------------
# !\file links.sh
# !\brief Verify ownership before removing or replacing generated links.
# Copyright (c) 2026. Colin J.D. Stewart. All rights reserved
# --------------------------------------------------------------------

# Keep ownership records when upgrading an existing checkout. Move only known files.
migrate_dependency_state() (
    [ ! -L bld ] && [ ! -L bld/deps ] || fail 'Linked legacy state directory'
    [ ! -L build ] && [ ! -L build/deps ] || fail 'Linked state directory'
    for entry in links.state resolved.paths; do
        old=bld/deps/$entry
        new=build/deps/$entry
        [ ! -L "$old" ] && [ ! -L "$new" ] || fail "Linked dependency state $entry"
        [ -f "$old" ] || continue
        [ ! -e "$new" ] || fail "Conflicting dependency state at $old and $new"
    done
    moved=no
    for entry in links.state resolved.paths; do
        if [ -f "bld/deps/$entry" ]; then
            mkdir -p build/deps
            mv "bld/deps/$entry" "build/deps/$entry"
            moved=yes
        fi
    done
    if [ "$moved" = yes ]; then
        rmdir bld/deps bld 2>/dev/null || :
    fi
)

# Inspect the link object itself, including dangling links.
owned_link() (
    type=$1 destination=$2 target=$3 operation=${4:-check}
    case "$type" in
        symlink)
            [ -L "$destination" ] && [ "$(readlink "$destination")" = "$target" ] || exit 1
            if [ "$operation" = remove ]; then unlink "$destination"; fi ;;
        junction)
            case "$(uname -s)" in MINGW*|MSYS*) ;; *) exit 1 ;; esac
            native_link=$(cygpath -aw "$destination")
            native_target=$(cygpath -aw "$target")
            MS_LINK="$native_link" MS_TARGET="$native_target" MS_OP="$operation" \
                powershell.exe -NoProfile -NonInteractive -Command '
                    $ErrorActionPreference = "Stop"
                    $item = Get-Item -LiteralPath $env:MS_LINK -Force
                    if ($item.LinkType -ne "Junction" -or $item.Target[0] -ne $env:MS_TARGET) {
                        throw "Changed junction"
                    }
                    if ($env:MS_OP -eq "remove") { [IO.Directory]::Delete($env:MS_LINK, $false) }
                ' ;;
        *) exit 1 ;;
    esac
)

# A stale or edited state file must never redirect cleanup through a linked parent.
clean_project() {
    [ -s "$state" ] || { printf 'No generated links to clean.\n'; return; }
    awk -F '\t' 'NF!=3 || $2 !~ /^\// || $3 !~ /^\// || seen[$2]++ { exit 1 }' "$state" ||
        fail "Malformed $state"
    tab=$(printf '\t')
    : > "$work/remove"
    while IFS="$tab" read -r kind link source; do
        case "$link" in
            */../*|*/./*|*/.git/*|"$work"/*|"$project/build/deps/"*|"$project/bld/deps/"*|"$project"|/|*'|'*)
                fail "Unsafe destination $link" ;;
        esac
        [ "$(absolute "$link" destination)" = "$link" ] || fail "Unexpected parent for $link"
        case "$link" in
            "$project/"*) ;;
            *) grep -Fxq "$link" "$work/destinations" || fail "No declared external destination for $link" ;;
        esac
        if [ ! -e "$link" ] && [ ! -L "$link" ]; then continue; fi
        owned_link "$kind" "$link" "$source" || fail "Changed link at $link. Nothing removed."
        printf '%s\t%s\t%s\n' "$kind" "$link" "$source" >> "$work/remove"
    done < "$state"
    while IFS="$tab" read -r kind link source; do
        owned_link "$kind" "$link" "$source" remove || fail "Cannot remove changed link at $link"
        printf 'Removed generated link %s\n' "$link"
    done < "$work/remove"
    unlink "$state"
}

recorded_target() {
    previous=$(LINK="$link" KIND="$kind" awk -F '\t' '
        $2 == ENVIRON["LINK"] {
            if (++found > 1 || $1 != ENVIRON["KIND"] || NF != 3 || $3 == "") exit 1
            print $3
        }
    ' "$work/state") || fail "Invalid link state for $link"
}

# Re-check the old target immediately before replacing a managed link.
publish_link() {
    recorded_target
    created=
    mkdir -p "$(dirname "$link")"
    if [ -n "$previous" ] && [ "$previous" != "$source" ]; then
        if [ -L "$link" ] || [ -e "$link" ]; then
            owned_link "$kind" "$link" "$previous" remove || fail "Changed link at $link"
        fi
        LINK="$link" awk -F '\t' '$2 != ENVIRON["LINK"]' "$work/state" > "$work/remaining"
        mv "$work/remaining" "$work/state"
    fi
    if [ "$kind" = junction ]; then
        created=$(windows_link "$source" "$link")
    elif [ ! -L "$link" ]; then
        ln -s "$source" "$link"
        created=created
    fi
    [ "$link" -ef "$source" ] || fail "Cannot verify $link"
    if [ "$created" = created ]; then
        record=$(printf '%s\t%s\t%s' "$kind" "$link" "$source")
        if ! grep -Fxq "$record" "$work/state"; then printf '%s\n' "$record" >> "$work/state"; fi
        printf 'Linked %s -> %s\n' "$link" "$source"
    fi
}
