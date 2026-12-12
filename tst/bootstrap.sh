#!/bin/sh
# --------------------------------------------------------------------
# !\file bootstrap.sh
# !\brief Build a fresh consumer using only its committed resolver and lock.
# Copyright (c) 2026. Colin J.D. Stewart. All rights reserved
# --------------------------------------------------------------------
set -eu
project=$(CDPATH= cd -P "$(dirname "$0")/.." && pwd -P)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export HOME=$tmp TMPDIR=$tmp GIT_ALLOW_PROTOCOL=file
export MAKESHIFT_HOME=$HOME/.makeshift
sh "$project/install.sh" </dev/null > "$tmp/log"
cli=$MAKESHIFT_HOME/bin/makeshift
cd "$tmp"
mkdir origin
cp -R "$project"/core "$project"/toolchains "$project"/modules "$project"/tools "$project"/makeshift.mk origin/
commit() {
    git init -q
    git add .
    git -c user.email=test@example.invalid -c user.name=Tests commit -qm initial
}
(cd origin && commit)
mkdir consumer
cd consumer
"$cli" init --yes
"$cli" deps vendor
if "$cli" deps vendor 2>/dev/null; then exit 1; fi
"$cli" deps clean
printf '@destination = dep/\nmakeshift2 = git:%s/origin\n' "$tmp" > .deps
"$cli" deps --dry-run resolve --format tsv > "$tmp/report"
grep -q 'planned.*unknown' "$tmp/report"
[ ! -e .deps.lock ] && [ ! -e "$MAKESHIFT_HOME/cache" ] || exit 1
"$cli" deps lock
mkdir -p src/bin
echo 'int main(void){return 0;}' > src/bin/main.c
commit
cd ..
git clone -q consumer fresh
cd fresh
export MAKESHIFT_HOME=$tmp/empty
mkdir "$tmp/bin"
printf '#!/bin/sh\nexit 99\n' > "$tmp/bin/makeshift"
chmod +x "$tmp/bin/makeshift"
export PATH="$tmp/bin:$PATH"
make help
[ ! -e dep ]
make -j4 DEPS_FROZEN=1
[ -f dep/makeshift2/makeshift.mk ]
make deps-clean
make DEPS_FROZEN=1 DEPS_OFFLINE=1
git diff --exit-code
mkdir ../local
printf 'local = path:../local\nother = path:../missing\n' >> .deps
sh .makeshift-bootstrap/deps.sh resolve local
[ dep/local -ef ../local ]
sh .makeshift-bootstrap/deps.sh list --format text | grep 'local  \[ready\]'
if sh .makeshift-bootstrap/deps.sh resolve unknown; then exit 1; fi
printf 'Fresh bootstrap tests passed.\n'
