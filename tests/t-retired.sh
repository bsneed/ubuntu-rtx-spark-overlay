#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-2.0-or-later
# pieces/retired.sh: the retired hid-asus piece comes off machines that have
# it, through install.sh, its --check and its --uninstall.
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
source "$(dirname "${BASH_SOURCE[0]}")/fakes.sh"

OLD="rtx-spark-hid-asus"

# install.sh with its real retired.sh and no pieces of its own.
setup() {
    load install.sh
    sandbox
    PIECES=""
}

# What the old piece left: DKMS 1.0 for the running kernel and its options.
old_installed() {
    setup
    DKMS_STATUS="$OLD/1.0, 7.0.0-test, aarch64: installed
$OLD/1.0, 6.9.0-old, aarch64: installed"
    mkdir -p "$T/src/$OLD-1.0"
    echo "options hid_asus fnlock_default=0" >"$(retired_hid_asus_conf)"
}

assert_removed() {
    eq "removes the package once" 1 "$(count "sudo dkms remove $OLD/1.0 --all")"
    absent "$T/src/$OLD-1.0"
    absent "$(retired_hid_asus_conf)"
    before "sudo dkms remove $OLD/1.0 --all" "sudo modprobe -r hid_asus"
    before "sudo modprobe -r hid_asus" "sudo modprobe hid_asus"
    has "restarts UPower" "sudo systemctl restart upower" "$(calls)"
    has "kicks gsd-power" "systemctl --user kill -s SIGKILL org.gnome.SettingsDaemon.Power.service" "$(calls)"
    has "every initramfs" "sudo update-initramfs -u -k all" "$(calls)"
    has "says so" "removed; the kernel's own hid-asus is loaded" "$(msgs)"
}

on_install() {
    old_installed
    main
    eq "succeeds" 0 $?
    assert_removed
}
t "install.sh takes the old hid-asus off and loads the kernel's" on_install

on_uninstall() {
    old_installed
    main --uninstall
    eq "succeeds" 0 $?
    assert_removed
}
t "install.sh --uninstall takes the old hid-asus off too" on_uninstall

any_version() {
    old_installed
    DKMS_STATUS="$OLD/0.9, 7.0.0-test, aarch64: built"
    rm -f "$(retired_hid_asus_conf)"
    main
    eq "succeeds" 0 $?
    has "removes 0.9" "sudo dkms remove $OLD/0.9 --all" "$(calls)"
    has "reloads" "sudo modprobe hid_asus" "$(calls)"
}
t "any version DKMS knows counts" any_version

added_only() {
    old_installed
    DKMS_STATUS="$OLD/1.0: added"
    rm -f "$(retired_hid_asus_conf)"
    main
    eq "succeeds" 0 $?
    eq "removes the added-only package" 1 "$(count "sudo dkms remove $OLD/1.0 --all")"
    absent "$T/src/$OLD-1.0"
    eq "DKMS no longer knows it" "" "$DKMS_STATUS"
}
t "a package DKMS has only added is removed too" added_only

options_only() {
    setup
    echo "options hid_asus fnlock_default=0" >"$(retired_hid_asus_conf)"
    main
    eq "succeeds" 0 $?
    absent "$(retired_hid_asus_conf)"
    lacks "no DKMS work" "dkms" "$(calls)"
    has "reloads without the options" "sudo modprobe hid_asus" "$(calls)"
    has "initramfs" "sudo update-initramfs -u -k all" "$(calls)"
}
t "a leftover options file alone is removed and applied" options_only

nothing_there() {
    setup
    DKMS_STATUS="rtx-spark-asus-atkd/1.0.1, 7.0.0-test, aarch64: installed"
    echo x >"$T/modprobe.d/other.conf"
    main
    eq "install: succeeds" 0 $?
    main --uninstall
    eq "uninstall: succeeds" 0 $?
    main --check
    eq "check: succeeds" 0 $?
    eq "runs nothing" "" "$(calls)"
    lacks "says nothing about it" "hid-asus" "$(msgs)"
    exists "$T/modprobe.d/other.conf"
}
t "nothing happens when the old hid-asus isn't there" nothing_there

check_changes_nothing() {
    old_installed
    main --check
    eq "succeeds" 0 $?
    eq "runs nothing" "" "$(calls)"
    exists "$(retired_hid_asus_conf)"
    exists "$T/src/$OLD-1.0"
    has "says what it would do" "remove the retired hid-asus piece" "$(msgs)"
}
t "--check reports the old hid-asus and changes nothing" check_changes_nothing

failure_reported() {
    local step
    for step in "dkms remove*" "rm -f *" "modprobe -r hid_asus" "modprobe hid_asus" "update-initramfs*"; do
        old_installed
        : >"$CALLS"
        : >"$MSGS"
        FAIL_ON="$step"
        main
        eq "$step: install fails" 1 $?
        has "$step: names it" "Failed: retired-hid-asus" "$(msgs)"
        lacks "$step: not reported removed" "removed; the kernel's own" "$(msgs)"
    done
    old_installed
    : >"$MSGS"
    FAIL_ON="dkms remove*"
    main --uninstall
    eq "uninstall fails" 1 $?
    has "uninstall names it" "Failed: retired-hid-asus" "$(msgs)"
}
t "a failure is reported and fails install.sh at the end" failure_reported

reload_fails_after_initramfs() {
    old_installed
    FAIL_ON="modprobe hid_asus"
    main
    eq "fails" 1 $?
    has "initramfs updated anyway" "sudo update-initramfs -u -k all" "$(calls)"
    has "says to reboot" "reboot to use it" "$(msgs)"
}
t "the initramfs is updated even when the reload fails" reload_fails_after_initramfs

pieces_still_run() {
    old_installed
    PIECES="here"
    here_describe() { echo "the here piece"; }
    here_applies() { return 0; }
    here_install() { record "install here"; }
    here_uninstall() { record "uninstall here"; }
    FAIL_ON="dkms remove*"
    main
    eq "fails" 1 $?
    has "the piece still installed" "install here" "$(calls)"
    before "sudo dkms remove" "install here"
}
t "a failed removal doesn't stop the pieces" pieces_still_run

upower_warns() {
    old_installed
    FAIL_ON="systemctl restart upower"
    main
    eq "still succeeds" 0 $?
    has "warns" "UPower did not restart" "$(msgs)"
}
t "UPower failing to restart only warns" upower_warns

finish
