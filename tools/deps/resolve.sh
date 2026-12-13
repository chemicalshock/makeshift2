#!/bin/sh
# --------------------------------------------------------------------
# !\file resolve.sh
# !\brief Resolve declared sources before publishing dependency links.
# Copyright (c) 2026. Colin J.D. Stewart. All rights reserved
# --------------------------------------------------------------------
set -eu
export LC_ALL=C
tools=$(CDPATH= cd -P "$(dirname "$0")" && pwd -P)
. "$tools/config.sh"
. "$tools/git.sh"
. "$tools/windows.sh"
. "$tools/links.sh"
. "$tools/inspect.sh"
project=$(pwd -P)
name=.deps
fail() { printf 'makeshift deps: %s: %s\n' "$name" "$*" >&2; exit 1; }
unavailable() {
    [ "$optional" = true ] || fail "$*"
    printf 'Skipping optional dependency %s: %s\n' "$name" "$*" >&2
    skipped=yes
}
acquire() {
    tries=0
    until mkdir "$1" 2>/dev/null; do
        [ "$tries" -lt 10 ] || fail "Cannot acquire $1. Check for an active process before removing a stale lock."
        tries=$((tries+1))
        sleep 1
    done
}
release_repo() {
    if [ -n "$temp" ]; then rm -rf "$temp"; temp=; fi
    if [ -n "$held" ]; then rmdir "$held"; held=; fi
}
cleanup() {
    release_repo
    rm -rf "$work"
}
# Canonicalise existing parents without following a final dependency link.
absolute() (
    case "$1" in
        '~') value=$HOME ;;
        '~/'*) value=$HOME/${1#??} ;;
        /*) value=$1 ;;
        [a-zA-Z]:[\\/]*)
            [ "$host" = windows ] || fail "Windows path on $host"
            value=$(cygpath -au "$1") ;;
        [a-zA-Z]:*) fail 'Drive-relative paths are unsupported' ;;
        *) value=$project/$1 ;;
    esac
    case "$value" in *'|'*|*[[:cntrl:]]*) fail 'Unsupported character in path' ;; esac
    while [ "${value%/}" != "$value" ]; do value=${value%/}; done
    case "${value##*/}" in
        ''|.|..) CDPATH= cd -P "${value:-/}" && pwd -P; exit ;;
    esac
    tail=/${value##*/}
    parent=${value%/*}
    while [ -n "$parent" ] && [ ! -d "$parent" ]; do
        [ ! -L "$parent" ] && [ ! -e "$parent" ] || fail "Invalid parent $parent"
        case "${parent##*/}" in
            ..) fail "Unresolved parent in $value" ;;
            .) ;;
            *) tail=/${parent##*/}$tail ;;
        esac
        parent=${parent%/*}
    done
    CDPATH= cd -L "${parent:-/}"
    base=$(pwd -P)
    if [ "${2:-}" = destination ] && [ "$(pwd -L)" != "$base" ]; then
        fail "Linked parent of $value"
    fi
    printf '%s%s\n' "${base%/}" "$tail"
)
check_link() {
    case "$link/" in
        "$project/.git/"*|"$project/.deps/"*|"$project/.deps.local/"*|"$project/.deps.lock/"*|"$project/build/deps/"*|"$project/bld/deps/"*|"$work/"*)
            fail "Reserved destination $link" ;;
    esac
    [ "$link" != / ] || fail 'Unsafe root destination'
    case "$project/" in "$link/"*) fail "Unsafe destination $link" ;; esac
    case "$link/" in "$cache/"*) fail 'Destination overlaps the dependency cache' ;; esac
    case "$cache/" in "$link/"*) fail 'Destination contains the dependency cache' ;; esac
    if [ -n "$source" ]; then
        case "$link/" in "$source/"*) fail 'Destination overlaps its source' ;; esac
        case "$source/" in "$link/"*) fail 'Source overlaps its destination' ;; esac
    fi
    if [ "$action" = check ]; then return; fi
    if [ "$kind" = symlink ] && [ -e "$link" ] && [ ! -L "$link" ]; then
        fail "Refusing to overwrite $link"
    fi
    if [ -e "$link" ] || [ -L "$link" ]; then
        recorded_target
        if [ -n "$previous" ]; then
            owned_link "$kind" "$link" "$previous" || fail "Changed link at $link"
        elif [ -n "$source" ] && [ "$kind" = symlink ]; then
            [ "$link" -ef "$source" ] || [ "$(readlink "$link")" = "$source" ] || fail "Conflicting link $link"
        fi
    fi
}

action=
selected=
force_offline=no
frozen=no
allow_local=no
local_config=yes
dry=no
format=auto
cache_option=
manifest=.deps
destination_option=
links_option=
while [ "$#" -gt 0 ]; do
    opt=$1
    case "$opt" in
        --offline) force_offline=yes ;;
        --no-local) local_config=no ;;
        --frozen) frozen=yes; local_config=no ;;
        --allow-local) allow_local=yes ;;
        --dry-run) dry=yes ;;
        --format|--cache|--links|--manifest|--destination)
            [ -n "${2:-}" ] || fail "Missing value for $opt"
            case "$opt" in
                --format) case "$2" in text|tsv) format=$2 ;; *) fail 'Expected text or tsv' ;; esac ;;
                --links) case "$2" in auto|none|junction|symlink) links_option=$2 ;; *) fail 'Invalid link type' ;; esac ;;
                --cache) cache_option=$2 ;;
                --manifest) manifest=$2 ;;
                --destination) destination_option=$2 ;;
            esac
            shift ;;
        -*|''|*[!a-zA-Z0-9._-]*) fail "Invalid argument $opt" ;;
        *)
            if [ -z "$action" ]; then
                case "$opt" in resolve|list|check|update|lock|clean) action=$opt ;; *) fail "Unknown command $opt" ;; esac
            else
                case "$action" in resolve|update) ;; *) fail "Unexpected argument $opt" ;; esac
                [ -z "$selected" ] || fail "Unexpected argument $opt"
                selected=$opt
            fi ;;
    esac
    shift
done
action=${action:-resolve}
plan_action=
if [ "$dry" = yes ]; then
    case "$action" in resolve|lock|update) plan_action=$action; action=list ;; list|check) ;; *) fail "Cannot preview $action" ;; esac
fi
case "$action/$format" in list/*|check/*|*/auto) ;; *) fail 'Use --format with list, check or --dry-run' ;; esac
if [ "$frozen" = yes ]; then
    case "$action" in resolve|check|list) ;; *) fail "Cannot use --frozen with $action" ;; esac
elif [ "$allow_local" = yes ]; then
    fail '--allow-local requires --frozen'
fi
case "$(uname -s)" in
    Linux*) host=linux ;;
    Darwin*) host=darwin ;;
    MINGW*|MSYS*) host=windows ;;
    *) fail 'Unsupported platform' ;;
esac
case "$manifest" in
    .deps) ;;
    */.deps)
        case "$cache_option" in ''|/*|'~'*|[A-Za-z]:*) ;; *) cache_option=$project/$cache_option ;; esac
        case "$destination_option" in ''|/*|'~'*|[A-Za-z]:*) ;; *) destination_option=$project/$destination_option ;; esac
        CDPATH= cd -P "$(dirname "$manifest")"
        project=$(pwd -P) ;;
    *) fail 'Expected a path ending in .deps' ;;
esac
case "$destination_option" in *'|'*|*[[:cntrl:]]*) fail 'Unsupported destination' ;; esac
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_COMMON_DIR
export GIT_TERMINAL_PROMPT=0 GIT_NO_LAZY_FETCH=1
# Do not let a manifest select arbitrary external Git remote helpers.
export GIT_ALLOW_PROTOCOL=${GIT_ALLOW_PROTOCOL-file:git:http:https:ssh}
state=build/deps/links.state
for file in .deps .deps.lock .deps.local "$state"; do
    [ ! -L "$file" ] && { [ ! -e "$file" ] || [ -f "$file" ]; } || fail "Unsafe file $file"
done
[ -f .deps ] || fail 'Run makeshift init first.'
[ ! -L build ] && [ ! -L build/deps ] || fail 'Linked state directory'
held= temp=
case "$action" in
    list|check)
        export GIT_ALLOW_PROTOCOL=''
        work=$(mktemp -d "${TMPDIR:-/tmp}/makeshift-inspect.XXXXXX") ;;
    *)
        work=$project/.makeshift-deps.lock
        acquire "$work" ;;
esac
trap cleanup EXIT
trap 'exit 1' HUP INT TERM
case "$action" in
    list|check)
        if [ ! -f "$state" ] && [ -f bld/deps/links.state ]; then
            [ ! -L bld ] && [ ! -L bld/deps ] && [ ! -L bld/deps/links.state ] || fail 'Linked legacy state'
            state=bld/deps/links.state
        fi ;;
    *) migrate_dependency_state ;;
esac
MS_DESTINATION=$destination_option read_manifest plan .deps "" 1 > "$work/plan"
if [ "$action" = clean ]; then
    : > "$work/destinations"
    while IFS='|' read -r name dest rest; do
        absolute "$dest" destination >> "$work/destinations"
    done < "$work/plan"
    clean_project
    exit 0
fi
if [ "$action" = lock ] || [ "$plan_action" = lock ]; then local_config=no; fi
: > "$work/overrides"
: > "$work/pins"
: > "$work/state"
: > "$work/ready"
: > "$work/paths"
: > "$work/active"
if [ -f "$state" ]; then cp "$state" "$work/state"; fi
if [ "$local_config" = yes ] && [ -f .deps.local ]; then
    awk -v file=.deps.local -v query=override -f "$tools/manifest.awk" .deps.local > "$work/overrides"
    awk -F '|' 'FILENAME==ARGV[1] {known[$1]=1; next} !($1 in known) {exit 1}' "$work/plan" "$work/overrides" ||
        fail 'Unknown dependency in .deps.local'
fi
if [ -f .deps.lock ]; then
    awk -v lock=1 -v file=.deps.lock -v query=plan -f "$tools/manifest.awk" .deps.lock > "$work/pins"
fi

while IFS='|' read -r name dest path url branch tag commit optional platform cache_root recursive offline links _; do
    case "$platform" in
        ''|all|"$host") ;;
        *) if [ "$action" = list ]; then printf '%s|inactive|||||||||||\n' "$name" >> "$work/active"; fi
           continue ;;
    esac
    [ "$force_offline" = no ] || offline=true
    override=$(awk -F '|' -v alias="$name" '(":" $1)==(":" alias) {print $2}' "$work/overrides")
    kind=${links_option:-${links:-auto}}
    if [ -n "$override" ]; then
        if [ "$action" = update ] || [ "$plan_action" = update ]; then
            # Reconcile the canonical pin without replacing the developer's link.
            kind=none
        else
            path=$override
            url=
        fi
    fi
    case "$host/$kind" in
        windows/auto) kind=junction ;;
        windows/symlink|linux/junction|darwin/junction) fail "Unsupported link type $kind" ;;
        */auto) kind=symlink ;;
    esac
    if [ -n "$cache_option" ]; then cache_root=$cache_option; fi
    cache=$(absolute "${cache_root:-${MAKESHIFT_HOME:-$HOME/.makeshift}/cache}")
    source=
    link=
    if [ -n "$path" ]; then
        source=$(absolute "$path")
        case "$source/" in "$work/"*|"$project/.git/"*|"$project/build/deps/"*|"$project/bld/deps/"*) fail 'Reserved source path' ;; esac
        if [ "$action" != list ] && [ "$action" != check ] && [ ! -d "$source" ]; then
            [ ! -e "$source" ] && [ ! -L "$source" ] || fail "Invalid source $source"
        fi
    fi
    if [ "$kind" != none ]; then
        if [ "$host" = windows ]; then
            printf '%s\n' "$dest" | awk '{
                gsub(/\\/,"/"); n=split(tolower($0),a,"/")
                for(i=1;i<=n;i++) if (a[i]!="." && a[i]!=".." &&
                    (a[i] ~ /^(con|prn|aux|nul|com[1-9]|lpt[1-9])(\.|$)/ || a[i] ~ /[. ]$/)) exit 1
            }' || fail "Reserved Windows path $dest"
        fi
        link=$(absolute "$dest" destination)
        case "$action" in
            resolve|check) check_link ;;
            update) if [ -z "$selected" ] || [ "$selected" = "$name" ]; then check_link; fi ;;
        esac
    fi
    printf '%s|%s|%s|%s|%s|%s|%s|%s|%s|%s|%s|%s|%s\n' \
        "$name" "$kind" "$link" "$source" "$url" "$branch" "$tag" "$commit" "$optional" \
        "$platform" "$cache" "$recursive" "$offline" >> "$work/active"
done < "$work/plan"

# Check every active declaration before fetching objects or publishing any link.
if [ "$frozen" = yes ]; then
    while IFS='|' read -r name kind link source url branch tag commit optional platform cache recursive offline; do
        [ "$kind" != inactive ] || continue
        if [ -z "$url" ]; then
            [ "$allow_local" = yes ] || fail 'Path-only dependency in frozen mode. Use --allow-local for provisioned paths.'
            printf '%s: allowing externally supplied path %s in frozen mode.\n' "$name" "$source" >&2
        else
            select_git
            [ "$pin_status" = matched ] || fail 'Frozen build needs a matching .deps.lock entry. Run makeshift deps lock.'
        fi
    done < "$work/active"
fi
name=$selected
if [ -n "$selected" ]; then
    awk -F'|' -v alias="$selected" '":" $1==":" alias && $2!="inactive" {found=1} END {exit !found}' "$work/active" ||
        fail "Unknown or inactive dependency"
fi
if [ "$action" = list ]; then inspect_project; exit 0; fi

# Resolve all destinations before cloning or writing into any source tree.
awk -F '|' '
    $3 != "" {
        for (d in paths) if (index(d "/", $3 "/")==1 || index($3 "/", d "/")==1) exit 1
        paths[$3]=1
    }
    $4 != "" { sources[$4]=1 }
    END {
        for (d in paths) for (s in sources)
            if (s=="/" || index(d "/",s "/")==1 || index(s "/",d "/")==1) exit 1
    }
' "$work/active" || fail 'Overlapping dependency sources or destinations'

if [ "$action" = check ]; then inspect_project; exit 0; fi
matched=no
while IFS='|' read -r name kind link source url branch tag commit optional platform cache recursive offline; do
    if [ -n "$selected" ] && [ "$selected" != "$name" ]; then continue; fi
    if [ "$action" != resolve ] && [ -z "$url" ]; then continue; fi
    matched=yes
    skipped=no
    if [ -z "$url" ] && [ ! -d "$source" ]; then
        unavailable "Missing directory $source"
        continue
    fi
    if [ -n "$url" ]; then
        prepare_git
        release_repo
        [ "$skipped" = no ] || continue
        if [ "$action" = lock ]; then continue; fi
    fi
    printf '%s|%s\n' "$name" "$source" >> "$work/paths"
    if [ "$kind" = none ]; then printf '%s %s\n' "$name" "$source"; continue; fi
    check_link
    printf '%s|%s|%s|%s\n' "$name" "$kind" "$link" "$source" >> "$work/ready"
done < "$work/active"

if [ -n "$selected" ] && [ "$matched" = no ]; then fail "No active Git dependency named $selected"; fi

if [ "$frozen" = yes ] && [ -s "$work/new-pins" ]; then fail 'Refusing to change frozen lock'; fi
# Merge selected pins without disturbing other aliases or platform records.
if [ -s "$work/new-pins" ] || [ "$action" = lock ]; then
    : >> "$work/new-pins"
    if [ -f .deps.lock ]; then
        awk -v action="$action" '
            FILENAME==ARGV[1] {split($0, fields, /[|]/); if (fields[4]!="") remote[fields[1]]=1; next}
            FILENAME==ARGV[2] {updated[$1]=1; next}
            {sub(/^\357\273\277/, ""); sub(/^[[:space:]]*/, ""); sub(/\r$/, "")}
            /^(@|#|$)/ {next}
            {
                alias=$0
                sub(/[[:space:]]*=.*/, "", alias)
                if (!(alias in updated) && (action!="lock" || alias in remote)) print
            }
        ' "$work/plan" "$work/new-pins" .deps.lock > "$work/other"
        cat "$work/other" >> "$work/new-pins"
    fi
    { printf '@version = 1\n\n'; sort "$work/new-pins"; } > "$work/lock"
    awk -v lock=1 -f "$tools/manifest.awk" "$work/lock"
fi
while IFS='|' read -r name kind link source; do
    publish_link
done < "$work/ready"
if [ -s "$work/state" ] && ! cmp -s "$work/state" "$state"; then
    mkdir -p build/deps
    mv "$work/state" "$state"
fi
if [ -f "$work/lock" ] && ! cmp -s "$work/lock" .deps.lock; then
    mv "$work/lock" .deps.lock
    printf 'Updated .deps.lock\n'
elif [ "$action" = lock ] || [ "$action" = update ]; then
    printf 'No lock changes.\n'
fi

# Never expand manifest paths as Make syntax. Only the header mapper reads this.
if [ "$action" = resolve ] && [ -z "$selected" ] && ! cmp -s "$work/paths" build/deps/resolved.paths; then
    mkdir -p build/deps
    mv "$work/paths" build/deps/resolved.paths
fi
