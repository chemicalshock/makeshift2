#!/bin/sh
# --------------------------------------------------------------------
# !\file deps.sh
# !\brief Add or remove project dependency declarations.
# Copyright (c) 2026. Colin J.D. Stewart. All rights reserved
# --------------------------------------------------------------------
set -eu
export LC_ALL=C
tools=$(CDPATH= cd -P "$(dirname "$0")" && pwd -P)
. "$tools/config.sh"
. "$tools/links.sh"
usage() {
    cat <<'HELP'
Usage: makeshift +dep [NAME] [--path DIR] [--git URL] [options]
       makeshift -dep [NAME] [--yes] [--clean]
       makeshift deps vendor|version
       makeshift deps [resolve] [NAME] [--dry-run] [--offline] [--no-local] [--frozen [--allow-local]]
       makeshift deps list|check [--no-local] [--format text|tsv]
  vendor       Copy the standalone resolver into .makeshift-bootstrap for Git.
  --dry-run    Inspect a resolution, lock or update without fetching or writing.
  --destination DIR  Override the default link directory.
  --manifest FILE    Read a project .deps file in another directory.
  --cache DIR  Override the shared cache root for this invocation.
  --links MODE Override the manifest link mode (auto, none, symlink, junction).
       makeshift deps clean
       makeshift deps lock [--offline]
       makeshift deps update [NAME]
       makeshift deps cache list|verify [--cache DIR]
       makeshift deps add|remove ...
  --frozen       Require matching pins and clean Git sources. Ignore .deps.local.
  --allow-local  Permit explicitly provisioned path-only sources in frozen mode.
  list     Show sources, destinations, revisions and status without fetching.
  check    Check dependencies without making repairs. Return nonzero on errors.
  clean    Remove verified generated links. Keep sources, cache and pins.
  lock     Reconcile the lock without advancing compatible pins.
  update   Refresh moving references for one or all Git dependencies.
Add options:
  --path DIR detects the local checkout's origin. Use --local to keep only the path.
  --branch NAME | --tag NAME | --commit FULL_ID
  --destination LINK  --cache DIR  --optional  --recursive
  --platform linux|darwin|windows|all
Without arguments, follow the prompts. Adding a declaration does not fetch files.
Removal leaves sources and links alone unless you request verified link cleanup.
HELP
}
fail() { printf 'makeshift deps: %s\n' "$*" >&2; exit 2; }
ask() {
    printf '%s' "$1" >&2
    IFS= read -r answer || fail 'Input ended. No changes made.'
    answer=${answer:-${2:-}}
}
regular() {
    [ ! -L "$1" ] && { [ ! -e "$1" ] || [ -f "$1" ]; } || fail "Unsafe file: $1"
}
query() {
    read_manifest "$1" "${2:-.deps}" "$name"
}
property() {
    case "$2" in ''|*'|'*|*[[:cntrl:]]*|' '*|*' ') fail "Invalid value for $1" ;; esac
    props="${props:+$props | }$1:$2"
}
# Read the same raw origin that resolution checks. Never inherit a parent repository.
checkout_origin() (
    unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_COMMON_DIR
    case "$1" in
        '~') dir=$HOME ;;
        '~/'*) dir=$HOME/${1#??} ;;
        *) dir=$1 ;;
    esac
    [ -e "$dir/.git" ] || exit 0
    git -C "$dir" config --local --get remote.origin.url 2>/dev/null || :
)

prompt_add() {
    if [ -z "$name" ]; then ask 'Dependency name: '; name=$answer; fi
    printf '1. Local directory\n2. Git repository\n3. Git repository with local checkout\n' >&2
    ask 'Source type [1]: ' 1
    type=$answer
    case "$type" in 1|2|3) ;; *) fail 'Choose 1, 2 or 3.' ;; esac
    if [ "$type" != 2 ]; then ask 'Local path: '; local_path=$answer; fi
    if [ "$type" != 1 ]; then
        origin=
        if [ "$type" = 3 ]; then origin=$(checkout_origin "$local_path"); fi
        if [ -n "$origin" ]; then
            printf 'Using origin from the local checkout.\n' >&2
        else
            ask 'Git URL: '
            origin=$answer
        fi
        property git "$origin"
        ask 'Revision type (default, branch, tag, commit) [default]: ' default
        case "$answer" in
            default) ;;
            branch|tag|commit) selector=$answer; ask "$selector: "; property "$selector" "$answer" ;;
            *) fail 'Invalid revision type.' ;;
        esac
    fi
    if [ "$type" != 2 ]; then property path "$local_path"; fi
    ask "Destination [$root/$name]: "
    if [ -n "$answer" ]; then property destination "$answer"; fi
    ask 'Optional [y/N]: ' n
    case "$answer" in y|Y|[Yy][Ee][Ss]) property optional true ;; n|N|[Nn][Oo]) ;; *) fail 'Answer yes or no.' ;; esac
}
select_name() {
    names=$(query list)
    [ -n "$names" ] || fail 'No dependencies to remove.'
    printf '%s\n' "$names" | awk '{print NR ". " $0}' >&2
    ask 'Select a dependency by number: '
    case "$answer" in ''|0*|*[!0-9]*) fail 'Invalid selection.' ;; esac
    name=$(printf '%s\n' "$names" | awk -v n="$answer" 'NR==n')
    [ -n "$name" ] || fail 'Invalid selection.'
}

# Only remove a recorded link at its exact project-relative destination.
clean_link() {
    state=build/deps/links.state
    [ ! -L build ] && [ ! -L build/deps ] || fail 'Linked state directory.'
    regular "$state"
    [ -f "$state" ] || return 0
    link=$(query destination)
    case "$link" in
        /*) absolute=$link ;;
        *) absolute=$(pwd -P)/$link ;;
    esac
    row=$(LINK="$absolute" awk -F '\t' '$2==ENVIRON["LINK"] {print NR}' "$state")
    [ -n "$row" ] || return 0
    case "$row" in *[!0-9]*) fail 'Duplicate link state.' ;; esac
    case "/$link/" in
        //*|*/../*|*/./*|*/.git/*|*/.makeshift-deps.lock/*|*\\*|*:*|*[[:cntrl:]]*)
            fail 'Cannot safely clean this destination.' ;;
    esac
    parent=$(CDPATH= cd -P "./$(dirname "./$link")" && pwd -P) || fail 'Missing link parent.'
    [ "$parent" = "${absolute%/*}" ] || fail 'Unexpected link parent.'
    kind=$(awk -F '\t' -v n="$row" 'NR==n && NF==3 {print $1}' "$state")
    target=$(awk -F '\t' -v n="$row" 'NR==n {print $3}' "$state")
    sed "${row}d" "$state" > "$work/state"
    owned_link "$kind" "$absolute" "$target" remove || fail "Changed link at $link."
    mv "$work/state" "$state"
    printf 'Removed generated link %s\n' "$link"
}

action=${1:-resolve}
case "$action" in
    help|-h|--help) usage; exit 0 ;;
    version|--version) printf 'Makeshift2 dependency manager 1\n'; exit 0 ;;
    vendor)
        [ "$#" -eq 1 ] || fail 'Usage: makeshift deps vendor'
        dir=.makeshift-bootstrap
        mkdir "$dir" || fail "Cannot create $dir. Existing bootstrap files are never overwritten."
        cp "$tools"/*.sh "$tools/manifest.awk" "$dir/"
        printf 'Commit %s alongside .deps, .deps.lock and the project makefile.\n' "$dir"
        exit 0 ;;
    cache) shift; exec sh "$tools/cache.sh" "$@" ;;
    list|check|clean|lock|update|resolve|--*) exec sh "$tools/resolve.sh" "$@" ;;
    add|remove) shift ;;
    *) usage >&2; exit 2 ;;
esac
name= props= yes=no clean=no local_path= explicit_git=no local_only=no
while [ "$#" -gt 0 ]; do
    case "$1" in
        -h|--help) usage; exit 0 ;;
        --yes|-y) yes=yes ;;
        --clean) clean=yes ;;
        --local) local_only=yes ;;
        --optional|--recursive) property "${1#--}" true ;;
        --git|--path|--branch|--tag|--commit|--destination|--cache|--platform)
            [ "$#" -gt 1 ] || fail "Missing value for $1"
            case "$1" in
                --path) local_path=$2 ;;
                --git) explicit_git=yes ;;
            esac
            property "${1#--}" "$2"; shift ;;
        -*) fail "Unknown option $1" ;;
        *) [ -z "$name" ] && [ -n "$1" ] || fail 'Expected one dependency name.'; name=$1 ;;
    esac
    shift
done
regular .deps
[ -f .deps ] || fail 'No .deps found. Run makeshift init first.'
original=$(cksum < .deps)
root=$(read_manifest root .deps)
if [ "$action" = add ]; then
    [ "$clean" = no ] || fail '--clean is for removal.'
    if [ "$local_only" = yes ]; then
        [ -n "$local_path" ] && [ "$explicit_git" = no ] || fail 'Use --local with --path and without --git.'
    elif [ -n "$local_path" ] && [ "$explicit_git" = no ]; then
        origin=$(checkout_origin "$local_path")
        if [ -n "$origin" ]; then
            path_props=$props
            props=
            property git "$origin"
            props="$props | $path_props"
        fi
    fi
    if [ -z "$props" ]; then
        [ "$yes" = no ] || fail 'Specify --path or --git for non-interactive addition.'
        prompt_add
    fi
else
    [ -z "$props" ] && [ "$local_only" = no ] || fail 'Source options are for addition.'
    if [ -z "$name" ]; then select_name; interactive=yes; else interactive=no; fi
fi
case "$name" in ''|[!a-zA-Z0-9]*|*[!a-zA-Z0-9._-]*) fail 'Invalid dependency name.' ;; esac
if [ "$action" = remove ]; then
    [ -n "$(query line)" ] || fail "Unknown dependency $name."
    if [ "$yes" = no ] && { [ -t 0 ] || [ "$interactive" = yes ]; }; then
        ask "Remove $name and its verified generated link, if present? [y/N]: " n
        case "$answer" in y|Y|[Yy][Ee][Ss]) clean=yes ;; *) printf 'Cancelled.\n'; exit 0 ;; esac
    fi
fi

work=.makeshift-deps.lock
mkdir "$work" 2>/dev/null || fail "Cannot acquire $work. Check for another dependency edit."
trap 'rm -f "$work/manifest" "$work/lock" "$work/state"; rmdir "$work"' EXIT
trap 'exit 1' HUP INT TERM
regular .deps
[ "$(cksum < .deps)" = "$original" ] || fail 'The manifest changed during editing. Try again.'
if [ "$action" = add ]; then
    cp -p .deps "$work/manifest"
    eol=
    if head -n 1 .deps | grep -q "$(printf '\r')$"; then eol=$(printf '\r'); fi
    if [ -s .deps ] && [ -n "$(tail -c 1 .deps)" ]; then printf '%s\n' "$eol" >> "$work/manifest"; fi
    printf '%s = %s%s\n' "$name" "$props" "$eol" >> "$work/manifest"
    query validate "$work/manifest"
    mv "$work/manifest" .deps
    printf 'Added %s to .deps.\n' "$name"
else
    line=$(query line)
    [ -n "$line" ] || fail "Unknown dependency $name."
    cp -p .deps "$work/manifest"
    sed "${line}d" .deps > "$work/manifest"
    regular .deps.lock
    if [ -f .deps.lock ]; then
        row=$(awk -v lock=1 -v file=.deps.lock -v query=line -v wanted="$name" -f "$tools/manifest.awk" .deps.lock)
        if [ -n "$row" ]; then
            cp -p .deps.lock "$work/lock"
            sed "${row}d" .deps.lock > "$work/lock"
        fi
    fi
    if [ "$clean" = yes ]; then clean_link; fi
    if [ -f "$work/lock" ]; then mv "$work/lock" .deps.lock; fi
    mv "$work/manifest" .deps
    printf 'Removed %s from .deps.\n' "$name"
fi
