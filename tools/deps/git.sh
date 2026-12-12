# --------------------------------------------------------------------
# !\file git.sh
# !\brief Prepare Git sources without modifying developer checkouts.
# Copyright (c) 2026. Colin J.D. Stewart. All rights reserved
# --------------------------------------------------------------------

safe_git() {
    git -c core.hooksPath=/dev/null -c core.fsmonitor=false -c protocol.ext.allow=never \
        -c submodule.recurse=false "$@"
}

# Gitlinks select exact nested revisions. Only a staged clone may initialise them.
submodules_ready() (
    statuses=$(GIT_ALLOW_PROTOCOL='' safe_git --no-optional-locks -C "$1" submodule status --recursive) || exit 1
    if printf '%s\n' "$statuses" | grep -q '^[+U-]'; then exit 1; fi
)

checkout_path() {
    variant=$1
    if [ "$recursive" = true ]; then variant=$variant-recursive; fi
    printf '%s/checkouts/%s/%s\n' "$cache" "$key" "$variant"
}

init_submodules() (
    if [ "$offline" = true ]; then
        submodules_ready "$1" || fail 'Recursive checkout missing offline. Prepare it online first.'
        exit 0
    fi
    # A network repository cannot request a clone of a local file through .gitmodules.
    case "$url" in
        /*|./*|../*|file://*|[A-Za-z]:[\\/]*) ;;
        *) GIT_ALLOW_PROTOCOL=$(printf '%s' "$GIT_ALLOW_PROTOCOL" | tr ':' '\n' |
               awk '/^(https|http|ssh|git)$/ {printf "%s%s",sep,$0;sep=":"}')
           export GIT_ALLOW_PROTOCOL ;;
    esac
    safe_git -C "$1" submodule update --quiet --init --checkout --recursive </dev/null ||
        fail 'Cannot prepare pinned submodules'
    submodules_ready "$1" || fail 'Submodule revision mismatch'
)

validate_git() {
    [ -e "$source/.git" ] && [ "$(safe_git -C "$source" rev-parse --is-inside-work-tree)" = true ] ||
        fail "$source is not a Git checkout"
    origin=$(safe_git -C "$source" config --local --get remote.origin.url) || fail "No origin at $source"
    [ "$origin" = "$url" ] || fail "Unexpected Git origin at $source. Check .deps or supply a path-only .deps.local override."
    current=$(safe_git -C "$source" rev-parse HEAD)
    changes=$(safe_git --no-optional-locks -C "$source" status --porcelain --ignore-submodules=none)
    if [ "$recursive" = true ] && ! submodules_ready "$source"; then
        if [ "$managed" = yes ]; then fail "Incomplete or divergent submodules in $source"; fi
        fail "Review submodules in $source and run git submodule update --init --recursive there."
    fi
    if [ "$frozen" = yes ]; then
        [ "$current" = "$pin" ] || fail "Frozen build requires $pin at $source (found $current)"
        [ -z "$changes" ] || fail "Frozen build requires a clean checkout at $source"
    fi
    if [ "$managed" = yes ]; then
        [ "$current" = "$revision" ] && [ -z "$changes" ] || fail "Modified cache checkout at $source"
    else
        if [ -n "$pin" ] && [ "$current" != "$pin" ]; then
            printf '%s: local HEAD %s differs from %s. Keeping local checkout.\n' "$name" "$current" "$pin" >&2
        fi
        if [ -n "$changes" ]; then
            printf '%s: using modified working tree at %s (%s).\n' "$name" "$source" "$current" >&2
        fi
    fi
}

select_git() {
    case "$url" in -*|*::*|*'|'*) fail 'Unsupported Git transport' ;; esac
    if [ -n "$branch" ]; then
        git check-ref-format "refs/heads/$branch" || fail 'Invalid branch'
        ref=refs/heads/$branch
        selector="branch:$branch | "
    elif [ -n "$tag" ]; then
        git check-ref-format "refs/tags/$tag" || fail 'Invalid tag'
        ref=refs/tags/$tag
        selector="tag:$tag | "
    elif [ -n "$commit" ]; then
        ref=$commit
        selector=
    else
        ref=HEAD
        selector='default:true | '
    fi
    pin=$commit
    key=$(printf '%s' "$url" | git -C / hash-object --stdin)
    locked=$(awk -F '|' -v alias="$name" '(":" $1)==(":" alias)' "$work/pins")
    pin_status=missing
    if [ -n "$locked" ]; then
        IFS='|' read -r _ _ _ old_url old_branch old_tag old_commit _ old_platform _ old_recursive _ _ old_default <<END
$locked
END
        expected_default=
        if [ "$ref" = HEAD ]; then expected_default=true; fi
        if [ "$url|$branch|$tag|${recursive:-false}|${platform:-all}|$expected_default" = \
             "$old_url|$old_branch|$old_tag|${old_recursive:-false}|${old_platform:-all}|$old_default" ] &&
           { [ -z "$commit" ] || [ "$commit" = "$old_commit" ]; }; then
            pin_status=matched
            pin=$old_commit
        else
            pin_status=mismatch
        fi
    fi
}

prepare_git() {
    select_git
    if [ "$action" = lock ] && [ "$pin_status" = matched ]; then return; fi
    if [ "$action" = resolve ] && [ "$pin_status" = mismatch ]; then
        fail 'Lock entry does not match the manifest. Run makeshift deps lock.'
    fi
    developer=no
    if [ -n "$source" ] && [ -d "$source" ]; then
        managed=no
        developer=yes
        validate_git
        if [ "$action" = resolve ]; then return; fi
    fi
    refresh=no
    if [ "$action" = update ] && [ -z "$commit" ]; then
        [ "$offline" != true ] || fail 'Cannot refresh a moving reference offline'
        refresh=yes
        pin=
    fi
    # A missing explicit checkout and cache-only declarations use the same object store.
    bare=$cache/repositories/$key.git
    mkdir -p "$cache/locks"
    acquire "$cache/locks/$key"
    held=$cache/locks/$key
    if [ ! -e "$bare" ]; then
        if [ "$offline" = true ]; then unavailable 'repository is unavailable offline'; return; fi
        mkdir -p "$cache/repositories"
        temp=$(mktemp -d "$cache/repositories/.clone.XXXXXX")
        if ! safe_git clone --quiet --bare --no-local -- "$url" "$temp/repo" </dev/null; then
            unavailable 'cannot clone repository'
            return
        fi
        mv "$temp/repo" "$bare"
        rmdir "$temp"
        temp=
    fi
    [ ! -L "$bare" ] && [ "$(safe_git -C "$bare" rev-parse --is-bare-repository)" = true ] &&
        [ "$(safe_git -C "$bare" config --local --get remote.origin.url)" = "$url" ] ||
        fail 'Cache identity mismatch'
    want=${pin:-$ref}
    if [ "$refresh" = yes ]; then
        # A private ref also keeps a changed remote default branch reachable.
        dest_ref=$ref
        if [ "$ref" = HEAD ]; then dest_ref=refs/makeshift/default; fi
        safe_git -C "$bare" fetch --quiet --no-tags origin "+$ref:$dest_ref" </dev/null ||
            fail "Unable to update $ref"
        want=$dest_ref
    elif [ "$want" = HEAD ] && safe_git -C "$bare" show-ref --verify --quiet refs/makeshift/default; then
        want=refs/makeshift/default
    fi
    if ! revision=$(safe_git -C "$bare" rev-parse --verify --quiet "$want^{commit}"); then
        if [ "$offline" = true ]; then unavailable "missing revision $want offline"; return; fi
        safe_git -C "$bare" fetch --quiet --no-tags origin "$want" </dev/null ||
            fail "Unable to fetch revision $want"
        revision=$(safe_git -C "$bare" rev-parse --verify 'FETCH_HEAD^{commit}')
    fi
    if [ -n "$pin" ] && [ "$revision" != "$pin" ]; then fail "Commit mismatch for $pin"; fi
    if [ "$pin_status" != matched ] || [ "$revision" != "$pin" ]; then
        suffix=
        if [ -n "$platform" ]; then suffix=" | platform:$platform"; fi
        printf '%s = git:%s | %scommit:%s | recursive:%s%s\n' "$name" "$url" "$selector" "$revision" "${recursive:-false}" "$suffix" >> "$work/new-pins"
    fi
    if [ "$action" = lock ]; then return; fi
    if [ "$developer" = yes ]; then
        if [ "$current" != "$revision" ]; then
            printf '%s: locked %s. Update your local checkout manually at %s.\n' "$name" "$revision" "$source" >&2
        fi
        return
    fi
    managed=no
    if [ -z "$source" ]; then
        source=$(checkout_path "$revision")
        managed=yes
        [ ! -L "$source" ] || fail 'Unexpected link in cached checkout'
    fi
    if [ ! -e "$source" ]; then
        parent=$(dirname "$source")
        mkdir -p "$parent"
        temp=$(mktemp -d "$parent/.checkout.XXXXXX")
        safe_git clone --quiet --local --no-hardlinks --no-checkout -- "$bare" "$temp/repo"
        safe_git -C "$temp/repo" remote set-url origin "$url"
        safe_git -C "$temp/repo" checkout --quiet --detach "$revision"
        if [ "$recursive" = true ]; then init_submodules "$temp/repo"; fi
        [ ! -e "$source" ] && [ ! -L "$source" ] || fail "Destination changed at $source"
        mv "$temp/repo" "$source"
        rmdir "$temp"
        temp=
    fi
    validate_git
}
