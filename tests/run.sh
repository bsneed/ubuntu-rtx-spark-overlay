#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-2.0-or-later
# Runs every test of the overlay. Nothing here touches the machine: each
# test works in a temp HOME against stand-ins for the commands the scripts run.
#   bash tests/run.sh
set -u
cd "$(dirname "${BASH_SOURCE[0]}")" || exit 1
rc=0
for test in t-*.sh; do
    echo "== $test"
    bash "$test" || rc=1
done
exit "$rc"
