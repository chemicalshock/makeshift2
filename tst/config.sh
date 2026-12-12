#!/bin/sh
# --------------------------------------------------------------------
# !\file config.sh
# !\brief Check global, project, local and command-line precedence.
# Copyright (c) 2026. Colin J.D. Stewart. All rights reserved
# --------------------------------------------------------------------
set -eu
project=$(CDPATH= cd -P "$(dirname "$0")/.." && pwd -P)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
cd "$tmp"
export HOME=$PWD MAKESHIFT_HOME="$PWD/my settings" GIT_ALLOW_PROTOCOL=''
mkdir "$MAKESHIFT_HOME" project library override
deps() { sh "$project/tools/deps/deps.sh" "$@"; }
printf '@cache = my cache\n@destination = links\n@offline = true\n' > "$MAKESHIFT_HOME/config"
echo 'lib = path:../library' > project/.deps
deps cache list | grep -F "$MAKESHIFT_HOME/my cache"
deps --manifest project/.deps list --format tsv | grep -F "$MAKESHIFT_HOME/links/lib"
echo '@destination = dep' >> project/.deps
echo 'lib = path:../override' > project/.deps.local
deps resolve --manifest project/.deps
[ project/dep/lib -ef override ]
deps --manifest project/.deps clean
deps --manifest project/.deps --no-local --destination cli resolve
[ cli/lib -ef library ]
deps --manifest project/.deps clean --destination cli
[ ! -e cli/lib ]
deps resolve --manifest project/.deps --links none
[ ! -e project/dep/lib ]
echo 'illegal = path:.' >> "$MAKESHIFT_HOME/config"
if deps --manifest project/.deps resolve; then exit 1; fi
[ ! -e project/dep/lib ]
printf 'Configuration tests passed.\n'
