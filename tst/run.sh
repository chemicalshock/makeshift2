#!/bin/sh
# --------------------------------------------------------------------
# !\file run.sh
# !\brief Run the integration suites with isolated fixtures.
# Copyright (c) 2026. Colin J.D. Stewart. All rights reserved
# --------------------------------------------------------------------
set -eu
cd "$(dirname "$0")"
case "$(uname -s)" in
    MINGW*|MSYS*) suites='config windows' ;;
    *) suites='install init deps config resolve dependency_commands frozen bootstrap build cross packages tooling' ;;
esac
for suite in $suites; do
    printf '\nRunning %s\n' "$suite"
    sh "./$suite.sh"
done
