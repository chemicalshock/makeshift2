#!/bin/sh
# --------------------------------------------------------------------
#
# !\file init.sh
# !\brief Initialise a project using the installed Makeshift2 checkout.
# !\author Colin J.D. Stewart
#
# --------------------------------------------------------------------
#             Copyright (c) 2026. Colin J.D. Stewart
#                     All rights reserved
# --------------------------------------------------------------------
set -eu

fail() {
    printf 'makeshift init: %s\n' "$*" >&2
    exit 1
}

usage() {
    printf '%s\n' 'Usage: makeshift init [--yes]' \
        'Initialise the current directory. Use --yes to accept the defaults.'
}

ask() {
    answer=$2
    if [ "$interactive" = yes ]; then
        printf '%s [%s]: ' "$1" "$2"
        IFS= read -r input || fail 'Initialisation cancelled.'
        answer=${input:-$2}
    fi
}

check_file() {
    [ ! -L "$1" ] && { [ ! -e "$1" ] || [ -f "$1" ]; } ||
        fail "Expected a regular file at $1."
}

check_directory() {
    [ ! -L "$1" ] && { [ ! -e "$1" ] || [ -d "$1" ]; } ||
        fail "Expected a directory at $1 without a symbolic link."
}

manifest() {
    printf '@destination = %s/\n\nmakeshift2 = path:%s\n' "$destination" "$source_path"
}

write_ignore() {
    for pattern in "/$destination/" /build/ /src/bld/ '/packages/*/src/bld/' /.deps.local \
        .fdsync/ '.fdsync-init-*/'; do
        if [ -f .gitignore ] && grep -Fxq "$pattern" .gitignore; then continue; fi
        if [ "$changed" = no ] && [ -s .gitignore ] && [ -n "$(tail -c 1 .gitignore)" ]; then
            printf '\n' >> .gitignore
        fi
        printf '%s\n' "$pattern" >> .gitignore
        changed=yes
    done
    if [ "$changed" = yes ]; then printf 'Updated .gitignore\n'; fi
}

. "$MAKESHIFT_HOME/makeshift2/tools/deps/windows.sh"
. "$MAKESHIFT_HOME/makeshift2/tools/deps/links.sh"

interactive=yes
[ "$#" -le 1 ] || { usage >&2; exit 2; }
case ${1:-} in
    --yes|-y) interactive=no ;;
    --help|-h) usage; exit 0 ;;
    '') [ -t 0 ] || interactive=no ;;
    *) usage >&2; exit 2 ;;
esac

checkout=$MAKESHIFT_HOME/makeshift2
[ -f "$checkout/makeshift.mk" ] || fail "Missing $checkout/makeshift.mk."
project=$(pwd -P)
source_dir=$(CDPATH= cd -P "$checkout" && pwd -P)
case "$project/" in "$source_dir/"*) fail 'Choose a project outside the Makeshift2 checkout.' ;; esac
source_path=$checkout
case "$checkout" in "$HOME/"*) source_path="~/${checkout#"$HOME/"}" ;; esac
case "$source_path$project" in *'|'*|*[[:cntrl:]]*) fail 'Unsupported character in path.' ;; esac

printf 'Initialising Makeshift2...\n'
check_file .deps
check_file .gitignore
create=yes
for file in GNUmakefile makefile Makefile; do
    if [ -e "$file" ] || [ -L "$file" ]; then
        create=no
        printf 'Keeping existing %s\n' "$file"
        break
    fi
done
if [ "$create" = yes ]; then
    ask 'Project name' "${project##*/}"
    name=$answer
    case "$name" in ''|[!a-zA-Z0-9]*|*[!a-zA-Z0-9_.-]*) fail 'Use a project name such as fracture-formats.' ;; esac
fi

if [ -f .deps ]; then
    destination=$(INIT_PATH="$source_path" LC_ALL=C awk -v query=init -v wanted=makeshift2 \
        -f "$checkout/tools/deps/manifest.awk" .deps)
    [ -n "$destination" ] || fail 'Existing .deps has no matching Makeshift2 installation. Leaving project unchanged.'
else
    ask 'Dependency directory' dep
    destination=${answer%/}
fi
case "$destination" in
    ''|[!a-zA-Z0-9]*|*[!a-zA-Z0-9_.-]*|build|bld) fail 'Choose a simple dependency directory name such as dep or vendor.' ;;
esac
if [ "$create" = yes ] && [ "$interactive" = yes ]; then
    printf 'Create a makefile? [Y/n]: '
    IFS= read -r reply || fail 'Initialisation cancelled.'
    case "$reply" in
        ''|y|Y|[Yy][Ee][Ss]) ;;
        n|N|[Nn][Oo]) create=no ;;
        *) fail 'Answer yes or no.' ;;
    esac
fi

link=$destination/makeshift2
state=build/deps/links.state
check_directory "$destination"
check_directory build
check_directory build/deps
check_dependency_state
check_file "$state"
kind=symlink
case "$(uname -s)" in MINGW*|MSYS*) kind=junction ;; esac
record=$(printf '%s\t%s\t%s' "$kind" "$project/$link" "$checkout")
if [ -f "$state" ]; then
    grep -Fxq "$record" "$state" || fail "Unexpected link state in $state."
fi
mkdir -p "$destination"
created=
if [ "$kind" = junction ]; then
    created=$(windows_link "$checkout" "$link")
elif [ -L "$link" ]; then
    [ "$link" -ef "$checkout" ] || fail "Conflicting link at $link."
elif [ -e "$link" ]; then
    fail "Refusing to overwrite $link."
else
    ln -s "$checkout" "$link"
    created=created
fi
[ "$link/makeshift.mk" -ef "$checkout/makeshift.mk" ] || fail "Cannot verify $link."
if [ "$created" = created ]; then
    mkdir -p build/deps
    if [ ! -f "$state" ]; then
        (set -C; printf '%s\n' "$record" > "$state")
    fi
    printf 'Linked %s\n' "$link"
fi
if [ ! -f .deps ]; then
    (set -C; manifest > .deps)
    printf 'Created .deps\n'
fi
changed=no
write_ignore
if [ "$create" = yes ]; then
    (set -C
    {
        printf 'PROJECT := %s\nTARGETS := native\n\n' "$name"
        printf 'ifeq ($(wildcard %s/makeshift.mk),)\n' "$link"
        cat <<'MAKE'
_makeshift_resolver := $(if $(wildcard .makeshift-bootstrap/deps.sh),sh .makeshift-bootstrap/deps.sh,makeshift deps)
_makeshift_bootstrap_options := $(if $(filter 1,$(DEPS_OFFLINE)),--offline) \
    $(if $(filter 1,$(DEPS_NO_LOCAL)),--no-local) \
    $(if $(filter 1,$(DEPS_FROZEN)),--frozen) \
    $(if $(filter 1,$(DEPS_ALLOW_LOCAL)),--allow-local)
ifneq ($(filter-out clean uninstall help deps-list deps-check deps-clean deps-lock deps-update,$(or $(MAKECMDGOALS),all)),)
ifeq ($(findstring n,$(firstword -$(MAKEFLAGS)))$(findstring q,$(firstword -$(MAKEFLAGS))),)
_makeshift_prepared := $(shell $(_makeshift_resolver) $(_makeshift_bootstrap_options) >&2 && printf ok)
ifneq ($(_makeshift_prepared),ok)
$(error Run makeshift deps to restore the Makeshift2 include)
endif
endif
endif
endif
MAKE
        printf 'ifneq ($(wildcard %s/makeshift.mk),)\ninclude %s/makeshift.mk\n' "$link" "$link"
        cat <<'MAKE'
else ifneq ($(filter-out clean uninstall help deps-list deps-check deps-clean deps-lock deps-update,$(or $(MAKECMDGOALS),all)),)
$(error Missing Makeshift2 include. Check the makeshift2 entry in .deps)
else
.PHONY: clean uninstall help deps-list deps-check deps-clean deps-lock deps-update
deps-list deps-check deps-clean deps-lock deps-update:
	@$(_makeshift_resolver) $(patsubst deps-%,%,$@) $(if $(filter deps-update,$@),$${DEP:+"$$DEP"}) $(_makeshift_bootstrap_options)
clean uninstall help:
	@echo "Run makeshift deps to restore the Makeshift2 include."
endif
MAKE
    } > makefile)
    printf 'Created makefile\n'
fi
printf 'Project initialised successfully.\n'
