#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-2.0-or-later
# install.sh: the root guard, and how main runs the pieces.
# shellcheck disable=SC2016  # $(id -u) is matched literally
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

# Two stand-in pieces: "here" applies, "away" doesn't. The retired-piece
# cleanup is stood in for too (tests/t-retired.sh tests the real one).
fake_pieces() {
    load install.sh
    retired_remove() { record "remove retired"; return "${RETIRED_RC:-0}"; }
    retired_check() { log "check retired"; }
    PIECES="here away"
    here_describe() { echo "the here piece"; }
    here_applies() { return 0; }
    here_install() { record "install here"; return "${HERE_RC:-0}"; }
    here_uninstall() { record "uninstall here"; return "${HERE_RC:-0}"; }
    away_describe() { echo "the away piece"; }
    away_applies() { return 1; }
    away_install() { record "install away"; }
    away_uninstall() { record "uninstall away"; }
}

installs_what_applies() {
    fake_pieces
    main
    eq "succeeds" 0 $?
    eq "removes retired pieces, then installs only the piece that applies" "remove retired
install here" "$(calls)"
    has "heads the piece" "== the here piece" "$(msgs)"
    has "says what it skipped" "skip the away piece: not this hardware" "$(msgs)"
}
t "main installs the pieces that apply and skips the rest" installs_what_applies

check_changes_nothing() {
    fake_pieces
    main --check
    eq "succeeds" 0 $?
    eq "installs nothing" "" "$(calls)"
    has "reports retired pieces" "check retired" "$(msgs)"
    has "lists what applies" "applies the here piece" "$(msgs)"
    has "lists what doesn't" "skip the away piece: not this hardware" "$(msgs)"
}
t "--check lists the pieces and installs nothing" check_changes_nothing

failure_reported() {
    fake_pieces
    PIECES="here here2"
    here2_describe() { echo "the second piece"; }
    here2_applies() { return 0; }
    here2_install() { record "install here2"; }
    HERE_RC=1
    main
    eq "fails" 1 $?
    has "keeps going after a failure" "install here2" "$(calls)"
    has "names the failed piece" "Failed: here" "$(msgs)"
    lacks "not the one that worked" "here2" "$(msgs | grep Failed)"
}
t "a failed piece doesn't stop the others, and main fails at the end" failure_reported

retired_failure_reported() {
    fake_pieces
    RETIRED_RC=1
    main
    eq "install fails" 1 $?
    has "still installs the pieces" "install here" "$(calls)"
    has "names it" "Failed: retired-hid-asus" "$(msgs)"
    : >"$CALLS"
    : >"$MSGS"
    main --uninstall
    eq "uninstall fails" 1 $?
    has "still removes the pieces" "uninstall away" "$(calls)"
    has "uninstall names it" "Failed: retired-hid-asus" "$(msgs)"
}
t "a failed retired-piece removal fails install.sh at the end" retired_failure_reported

bad_argument() {
    fake_pieces
    main --bogus
    eq "usage error" 2 $?
    has "shows usage" "Usage:" "$(msgs)"
    eq "installs nothing" "" "$(calls)"
    main --help
    eq "help succeeds" 0 $?
    eq "help installs nothing" "" "$(calls)"
    has "help explains --check" "--check      list what applies" "$(msgs)"
    has "help explains --uninstall" "--uninstall  remove every piece" "$(msgs)"
}
t "unknown arguments show usage and install nothing" bad_argument

real_pieces_registered() {
    load install.sh
    local piece fn
    for piece in $PIECES; do
        for fn in describe applies install uninstall; do
            declare -F "${piece}_$fn" >/dev/null || fail "$piece has no ${piece}_$fn"
        done
    done
    eq "the pieces, in order" "asus_atkd n1x_wake_timer" "$PIECES"
    lacks "hid_asus is retired" "hid_asus" "$PIECES"
    if declare -F hid_asus_install >/dev/null; then fail "hid_asus_install still defined"; fi
}
t "every listed piece has describe, applies, install and uninstall" real_pieces_registered

uninstall_everything() {
    fake_pieces
    main --uninstall
    eq "succeeds" 0 $?
    eq "every piece, whatever the hardware" "remove retired
uninstall here
uninstall away" "$(calls)"
    has "heads each" "== remove the away piece" "$(msgs)"
}
t "--uninstall removes every piece, even ones for other hardware" uninstall_everything

uninstall_failure() {
    fake_pieces
    HERE_RC=1
    main --uninstall
    eq "fails" 1 $?
    has "keeps going" "uninstall away" "$(calls)"
    has "names the failed piece" "Failed: here" "$(msgs)"
}
t "--uninstall keeps going past a failure and fails at the end" uninstall_failure

guard_before_main() {
    has "checks root before main" 'refuse_root "$(id -u)" || exit 1
    main "$@"' "$(cat "$ROOT/install.sh")"
}
t "install.sh refuses root before main runs" guard_before_main

stops_as_root() {
    local out rc=0
    mkdir -p "$T/bin"
    printf '#!/bin/sh\n[ "$1" = "-u" ] && echo 0 || /usr/bin/id "$@"\n' >"$T/bin/id"
    printf '#!/bin/sh\necho "sudo $*" >>"%s"\nexit 1\n' "$CALLS" >"$T/bin/sudo"
    chmod +x "$T/bin/id" "$T/bin/sudo"
    out="$(PATH="$T/bin:$PATH" bash "$ROOT/install.sh" 2>&1)" || rc=$?
    eq "exits 1" 1 "$rc"
    has "says not to use sudo" "Don't run this as root or with sudo" "$out"
    eq "never reaches sudo" "" "$(calls)"
}
t "install.sh run as root stops before doing anything" stops_as_root

refuse_root_user() {
    load lib/common.sh
    refuse_root 1000
    eq "a user goes ahead" 0 $?
    eq "quietly" "" "$(msgs)"
}
t "refuse_root lets an ordinary user through" refuse_root_user

kernel_release_override() {
    load lib/common.sh
    KREL="1.2.3-test"
    eq "KREL wins" "1.2.3-test" "$(kernel_release)"
    unset KREL
    eq "else the running kernel" "$(uname -r)" "$(kernel_release)"
}
t "kernel_release takes KREL, else uname -r" kernel_release_override

finish
