# --------------------------------------------------------------------
# !\file inspect.sh
# !\brief Inspect local sources and links without resolving or fetching.
# Copyright (c) 2026. Colin J.D. Stewart. All rights reserved
# --------------------------------------------------------------------

report() {
    if [ "$format" = text ]; then
        printf '%s  [%s]\n' "$name" "$1"
        if [ -n "$revision" ]; then printf '  Revision     %s\n' "$revision"; fi
        if [ -n "$pin" ]; then printf '  Pin          %s\n' "$pin"; fi
        if [ -n "$source" ]; then printf '  Source       %s\n' "$source"; fi
        if [ -n "$link" ]; then printf '  Destination  %s\n' "$link"; fi
    else
        printf '%s\t%s\t%s\t%s\t%s\t%s\n' "$name" "$1" "${revision:--}" "${pin:--}" "${source:--}" "${link:--}"
    fi
    case "$1" in
        ready|skipped|inactive) ;;
        *) problems=yes ;;
    esac
}

inspect_one() {
    revision= pin=
    status=ready
    if [ -n "$url" ]; then
        select_git
        if [ "$pin_status" = mismatch ]; then report lock-mismatch; return; fi
        if [ -z "$source" ]; then
            if [ -z "$pin" ]; then
                if [ "$optional" = true ]; then report skipped; else report unlocked; fi
                return
            fi
            source=$(checkout_path "$pin")
            if [ -L "$source" ]; then report cache-conflict; return; fi
        fi
    fi
    if [ ! -d "$source" ]; then
        if [ "$kind" != none ] && { [ -L "$link" ] || [ -e "$link" ]; }; then
            report link-conflict
            return
        fi
        if [ -e "$source" ] || [ -L "$source" ]; then report invalid-source
        elif [ "$optional" = true ]; then report skipped
        else report missing-source
        fi
        return
    fi
    if [ -n "$url" ]; then
        if [ ! -e "$source/.git" ] || ! revision=$(safe_git -C "$source" rev-parse --verify HEAD 2>/dev/null); then
            report invalid-checkout
            return
        fi
        if [ "$(safe_git -C "$source" config --local --get remote.origin.url)" != "$url" ]; then
            report wrong-origin
            return
        fi
        if [ "$recursive" = true ] && ! submodules_ready "$source"; then report submodule-mismatch; return; fi
        if [ -n "$pin" ] && [ "$revision" != "$pin" ]; then status=divergent; fi
        changes=$(safe_git --no-optional-locks -C "$source" status --porcelain --ignore-submodules=none)
        if [ -n "$changes" ]; then status=dirty; fi
    fi
    if [ "$kind" != none ]; then
        if [ ! -e "$link" ] && [ ! -L "$link" ]; then report missing-link; return; fi
        if [ "$kind" = symlink ]; then
            if [ ! -L "$link" ] || [ ! "$link" -ef "$source" ]; then report link-conflict; return; fi
        elif ! owned_link "$kind" "$link" "$source"; then report link-conflict; return
        fi
        recorded_target
        if [ -n "$previous" ] && { [ "$previous" != "$source" ] || ! owned_link "$kind" "$link" "$previous"; }; then
            report changed-link
            return
        fi
    fi
    report "$status"
}

inspect_project() {
    problems=no
    if [ "$format" = auto ]; then
        if [ -t 1 ]; then format=text; else format=tsv; fi
    fi
    if [ "$format" = tsv ]; then printf 'NAME\tSTATUS\tREVISION\tPIN\tSOURCE\tDESTINATION\n'; fi
    while IFS='|' read -r name kind link source url branch tag commit optional platform cache recursive offline; do
        if [ -n "$selected" ] && [ "$selected" != "$name" ]; then continue; fi
        if [ "$kind" = inactive ]; then revision= pin=; report inactive; continue; fi
        if [ -n "$plan_action" ] && [ -n "$url" ]; then
            select_git
            if [ -z "$commit" ] && { [ "$plan_action" = update ] || [ "$pin_status" != matched ]; }; then
                revision=unknown
                report planned
                continue
            fi
        fi
        inspect_one
    done < "$work/active"
    if [ "$action" = check ] && [ "$problems" = yes ]; then exit 1; fi
}
