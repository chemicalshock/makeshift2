#!/bin/sh
# Makeshift2 managed launcher
set -eu
MAKESHIFT_HOME=$(CDPATH= cd -P "$(dirname "$0")/.." && pwd -P)
export MAKESHIFT_HOME
checkout=$MAKESHIFT_HOME/makeshift2
case ${1:-} in
    +dep) shift; exec sh "$checkout/tools/deps/deps.sh" add "$@" ;;
    -dep) shift; exec sh "$checkout/tools/deps/deps.sh" remove "$@" ;;
    deps) shift; exec sh "$checkout/tools/deps/deps.sh" "$@" ;;
esac
if [ "${1:-}" = init ]; then
    shift
    exec sh "$checkout/tools/init.sh" "$@"
fi
if [ "${1:-}" = update ]; then
    [ "$#" -eq 1 ] || { printf 'Usage: makeshift update\n' >&2; exit 2; }
    source_dir=$checkout
    if [ -f "$checkout/.makeshift-local" ]; then
        source_dir=$(cat "$checkout/.makeshift-source")
    fi
    if [ ! -f "$source_dir/install.sh" ] || [ ! -e "$source_dir/.git" ]; then
        printf 'Missing Makeshift2 source at %s. Rerun install.sh from your checkout.\n' "$source_dir" >&2
        exit 1
    fi
    exec sh "$source_dir/install.sh" --update
fi
if [ -f "$checkout/bin/makeshift" ]; then
    exec sh "$checkout/bin/makeshift" "$@"
fi
case ${1:-help} in
    version|--version)
        if [ -f "$checkout/.makeshift-local" ]; then
            revision=$(cat "$checkout/.makeshift-version")
        else
            revision=$(git -C "$checkout" rev-parse --short HEAD)
        fi
        printf 'Makeshift2 %s\n' "$revision" ;;
    help|--help|-h) printf 'Usage: makeshift init [--yes] | +dep | -dep | deps | update | --version | --help\n  init      Initialise the current project.\n  +dep      Add a dependency (deps add).\n  -dep      Remove a dependency (deps remove).\n  deps      Prepare dependencies or run list, check, clean, lock or update.\n  update    Refresh this Makeshift2 installation.\n' ;;
    *) printf 'Unknown command. Run makeshift --help.\n' >&2; exit 2 ;;
esac
