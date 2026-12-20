#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-2.0-or-later
# pieces/n1x-wake-timer.sh: when it applies and what it installs.
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
source "$(dirname "${BASH_SOURCE[0]}")/fakes.sh"
source "$(dirname "${BASH_SOURCE[0]}")/wake_timer_fixtures.sh"

applies() {
    laptop
    n1x_wake_timer_applies
    eq "ProArt P16 H7607BA" 0 $?
    product "83N7"
    n1x_wake_timer_applies
    eq "Yoga 83N7" 0 $?
    local other
    for other in "ProArt P16" "ProArt P16 H7607BA2" "ProArt P16 H7607BAX" "83N" "83N7A" "X83N7" \
        "ProArt P16 H7607BA " "proart p16 h7607ba" "ProArt P14 H7407BA" ""; do
        product "$other"
        n1x_wake_timer_applies
        eq "not '$other'" 1 $?
    done
    rm -f "$T/dmi/product_name"
    n1x_wake_timer_applies
    eq "no product_name" 1 $?
    eq "quietly" "" "$(msgs)"
}
t "applies only to the two product names the module binds on" applies

no_version() {
    laptop
    sed -i.bak '/^PACKAGE_VERSION=/d' "$(DRV)/dkms.conf"
    n1x_wake_timer_install
    eq "fails" 1 $?
    has "says why" "No PACKAGE_VERSION" "$(msgs)"
    eq "runs nothing" "" "$(calls)"
}
t "a dkms.conf without a version stops the install" no_version

fresh_install() {
    laptop
    n1x_wake_timer_install
    eq "succeeds" 0 $?
    has "builds" "sudo dkms build $PKG/$VER -k 7.0.0-test" "$(calls)"
    exists "$T/src/$PKG-$VER/n1x_wake_timer.c"
    eq "options" "$OPTIONS_TEXT" "$(cat "$(n1x_wake_timer_options)")"
    eq "loads at boot" "n1x_wake_timer" "$(cat "$(n1x_wake_timer_autoload)")"
    eq "the hook is upstream's" "" "$(diff "$ROOT/drivers/n1x-wake-timer/n1x-wake-timer.sleep" "$(n1x_wake_timer_hook)")"
    exists "$(find "$(n1x_wake_timer_hook)" -prune -perm 755)"
    has "hook installed 755" "sudo install -m 755 $(DRV)/n1x-wake-timer.sleep $(n1x_wake_timer_hook)" "$(calls)"
    has "loads" "sudo modprobe n1x_wake_timer" "$(calls)"
    lacks "nothing to unload first" "modprobe -r" "$(calls)"
    before "sudo dkms install" "sudo modprobe n1x_wake_timer"
    before "sudo install -m 644 $(DRV)/n1x-wake-timer-options.conf" "sudo modprobe n1x_wake_timer"
    lacks "no initramfs" "update-initramfs" "$(calls)"
    has "says so" "n1x_wake_timer loaded; wakes every 7200 s" "$(msgs)"
}
t "a fresh install builds, writes the three files and loads the module" fresh_install

already_current() {
    installed
    n1x_wake_timer_install
    eq "succeeds" 0 $?
    eq "runs nothing" "" "$(calls)"
    has "says so" "$PKG $VER is already built for 7.0.0-test" "$(msgs)"
}
t "nothing happens when it's built, set up and loaded" already_current

not_loaded() {
    installed
    rm -rf "$T/module/n1x_wake_timer"
    n1x_wake_timer_install
    eq "succeeds" 0 $?
    lacks "no rebuild" "dkms" "$(calls)"
    eq "only loads it" "sudo modprobe n1x_wake_timer" "$(calls)"
}
t "a built but unloaded module is loaded" not_loaded

rebuild_reloads() {
    installed
    echo "/* edited */" >>"$(DRV)/n1x_wake_timer.c"
    n1x_wake_timer_install
    eq "succeeds" 0 $?
    has "rebuilds" "sudo dkms build $PKG/$VER" "$(calls)"
    before "sudo dkms install" "sudo modprobe -r n1x_wake_timer"
    before "sudo modprobe -r n1x_wake_timer" "sudo modprobe n1x_wake_timer"
    lacks "options untouched" "$T/modprobe.d" "$(calls)"
    lacks "autoload untouched" "$T/modules-load.d" "$(calls)"
    lacks "hook untouched" "$T/system-sleep" "$(calls)"
}
t "a rebuild unloads the old module and loads the new one" rebuild_reloads

options_drift() {
    installed
    echo "options n1x_wake_timer period=60" >"$(n1x_wake_timer_options)"
    n1x_wake_timer_install
    eq "succeeds" 0 $?
    lacks "no rebuild" "dkms" "$(calls)"
    eq "options corrected" "$OPTIONS_TEXT" "$(cat "$(n1x_wake_timer_options)")"
    before "sudo modprobe -r n1x_wake_timer" "sudo modprobe n1x_wake_timer"
}
t "changed options are put back and the module reloaded to take them" options_drift

hook_drift() {
    installed
    chmod 644 "$(n1x_wake_timer_hook)"
    n1x_wake_timer_install
    eq "mode: succeeds" 0 $?
    exists "$(find "$(n1x_wake_timer_hook)" -prune -perm 755)"
    installed
    : >"$CALLS"
    echo "# edited" >>"$(n1x_wake_timer_hook)"
    n1x_wake_timer_install
    eq "content: succeeds" 0 $?
    eq "hook restored" "" "$(diff "$(DRV)/n1x-wake-timer.sleep" "$(n1x_wake_timer_hook)")"
    rm -f "$(n1x_wake_timer_autoload)"
    : >"$CALLS"
    n1x_wake_timer_install
    eq "autoload: succeeds" 0 $?
    exists "$(n1x_wake_timer_autoload)"
}
t "a changed or non-executable hook and a missing autoload file are put back" hook_drift

other_kernel() {
    laptop
    KREL="7.0.0-next"
    n1x_wake_timer_install
    eq "succeeds" 0 $?
    has "builds for KREL" "sudo dkms build $PKG/$VER -k 7.0.0-next" "$(calls)"
    exists "$(n1x_wake_timer_options)"
    lacks "doesn't load into the running kernel" "sudo modprobe" "$(calls)"
    has "says when" "Takes effect when 7.0.0-next boots" "$(msgs)"
}
t "building for a kernel that isn't running leaves the running one alone" other_kernel

stops_for_rival() {
    local f
    for f in "DKMS" "DKMS-added" "$T/modules-load.d/n1x-wake-timer.conf" "$T/modprobe.d/n1x-wake-timer.conf" \
        "$T/system-sleep/n1x-wake-timer"; do
        laptop
        rm -f "$T"/modules-load.d/* "$T"/modprobe.d/* "$T"/system-sleep/*
        : >"$CALLS"
        : >"$MSGS"
        if [[ "$f" == DKMS ]]; then
            DKMS_STATUS="n1x-83n7/20261127, 7.0.0-test, aarch64: installed"
        elif [[ "$f" == DKMS-added ]]; then
            DKMS_STATUS="n1x-83n7/20261127: added"
        else
            echo x >"$f"
        fi
        n1x_wake_timer_install
        eq "$f: fails" 1 $?
        has "$f: names upstream" "amurgola/yoga-9-16n1x11-linux is already installed" "$(msgs)"
        eq "$f: touches nothing" "" "$(calls)"
        absent "$(n1x_wake_timer_hook)"
        if [[ "$f" == DKMS* ]]; then
            has "$f: says how" "sudo dkms remove n1x-83n7/<version> --all; sudo rm -rf /usr/src/n1x-83n7-*  (found 20261127)" "$(msgs)"
        else
            has "$f: says how" "sudo rm -f $f" "$(msgs)"
            lacks "$f: no DKMS advice" "dkms remove" "$(msgs)"
        fi
    done
}
t "stops when upstream's own wake timer is installed" stops_for_rival

build_fails() {
    laptop
    FAIL_ON="dkms build*"
    n1x_wake_timer_install
    eq "fails" 1 $?
    has "says so" "$PKG $VER did not build for 7.0.0-test" "$(msgs)"
    lacks "nothing loaded" "sudo modprobe" "$(calls)"
    absent "$(n1x_wake_timer_options)"
    absent "$(n1x_wake_timer_hook)"
}
t "a failed build stops before anything is written or loaded" build_fails

file_write_fails() {
    local target
    for target in "*/modprobe.d/*" "*/modules-load.d/*" "*/system-sleep/*"; do
        laptop
        : >"$CALLS"
        : >"$MSGS"
        FAIL_ON="install -m * $target"
        n1x_wake_timer_install
        eq "$target: fails" 1 $?
        has "$target: says so" "Could not write" "$(msgs)"
        lacks "$target: nothing loaded" "sudo modprobe" "$(calls)"
    done
}
t "a file that can't be written stops the install" file_write_fails

load_fails() {
    laptop
    FAIL_ON="modprobe n1x_wake_timer"
    n1x_wake_timer_install
    eq "fails" 1 $?
    has "says where to look" "see: sudo dmesg | grep n1x_wake_timer" "$(msgs)"
    installed
    : >"$CALLS"
    : >"$MSGS"
    echo "/* edited */" >>"$(DRV)/n1x_wake_timer.c"
    FAIL_ON="modprobe -r n1x_wake_timer"
    n1x_wake_timer_install
    eq "won't unload: fails" 1 $?
    has "won't unload: says where" "see: sudo dmesg | grep n1x_wake_timer" "$(msgs)"
}
t "a module that won't load or unload fails the install" load_fails

period_mismatch() {
    laptop
    PERIOD=0
    n1x_wake_timer_install
    eq "fails" 1 $?
    has "says what it read" "loaded with period '0', not 7200" "$(msgs)"
    has "says where to look" "see: sudo dmesg | grep n1x_wake_timer" "$(msgs)"
    lacks "not reported loaded" "wakes every" "$(msgs)"
}
t "a module that loads with the wrong period fails the install" period_mismatch

finish
