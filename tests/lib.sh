# shellcheck shell=bash
# SPDX-License-Identifier: GPL-2.0-or-later
# Shared by the overlay tests. Sourced, not run.
#
# Each test is a function run in its own subshell with a temp HOME, so tests
# cannot see each other's state or the real home directory. Commands the
# scripts would run for real (ssh, git, systemctl, sudo, curl...) are replaced
# inside each test by shell functions that record their arguments.
#
# Written for bash 3.2, so the tests run on a Mac as well as on Linux.

set -u
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SUITE_TMP="$(mktemp -d "${TMPDIR:-/tmp}/overlay-tests.XXXXXX")"
FAILFILE="$SUITE_TMP/fails"
: >"$FAILFILE"
TESTS=0

# The scripts' logging, captured so a test can assert on what was said.
# Called again after sourcing a whole script, which brings its own.
capture_logging() {
    log() { echo "log: $*" >>"$MSGS"; }
    ok() { echo "ok: $*" >>"$MSGS"; }
    warn() { echo "warn: $*" >>"$MSGS"; }
    err() { echo "err: $*" >>"$MSGS"; }
}
capture_logging

# load SCRIPT: source one of the scripts for its functions. Its main does
# not run, and its `set -e` is undone so a test can look at exit statuses.
load() {
    # shellcheck source=/dev/null
    source "$ROOT/$1"
    set +e +o pipefail
    capture_logging
}

# t NAME FUNCTION: run one test in a subshell with a fresh sandbox.
t() {
    TESTS=$((TESTS + 1))
    local dir="$SUITE_TMP/$TESTS"
    mkdir -p "$dir/home"
    (
        NAME="$1"
        T="$dir"
        HOME="$dir/home"
        MSGS="$dir/msgs"
        CALLS="$dir/calls"
        : >"$MSGS"
        : >"$CALLS"
        cd "$dir" || exit 1
        "$2"
    ) || echo "$1: the test itself exited $?" >>"$FAILFILE"
}

fail() { echo "$NAME: $1" >>"$FAILFILE"; }

eq() { # eq WHAT WANT GOT
    [[ "$2" == "$3" ]] || fail "$1: wanted '$2', got '$3'"
}

has() { # has WHAT NEEDLE HAYSTACK
    [[ "$3" == *"$2"* ]] || fail "$1: no '$2' in '$3'"
}

lacks() { # lacks WHAT NEEDLE HAYSTACK
    [[ "$3" != *"$2"* ]] || fail "$1: found '$2'"
}

exists() { [[ -e "$1" ]] || fail "missing $1"; }
absent() { [[ ! -e "$1" ]] || fail "should not exist: $1"; }

msgs() { cat "$MSGS"; }
calls() { cat "$CALLS"; }
# record ARGS...: what a stand-in function was called with.
record() { echo "$*" >>"$CALLS"; }

finish() {
    local n
    n="$(grep -c '' "$FAILFILE" || true)"
    if [[ "$n" -ne 0 ]]; then
        sed 's/^/FAIL /' "$FAILFILE"
        echo "$n failure(s) in $TESTS tests"
        rm -rf "$SUITE_TMP"
        exit 1
    fi
    echo "ok: $TESTS tests"
    rm -rf "$SUITE_TMP"
}
