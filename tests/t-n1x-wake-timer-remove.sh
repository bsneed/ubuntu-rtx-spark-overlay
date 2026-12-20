#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-2.0-or-later
# pieces/n1x-wake-timer.sh: what it removes and what it never touches, and
# checks on drivers/n1x-wake-timer itself.
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
source "$(dirname "${BASH_SOURCE[0]}")/fakes.sh"
source "$(dirname "${BASH_SOURCE[0]}")/wake_timer_fixtures.sh"

uninstall_all() {
    installed
    n1x_wake_timer_uninstall
    eq "succeeds" 0 $?
    before "sudo modprobe -r n1x_wake_timer" "sudo dkms remove $PKG/$VER --all"
    absent "$T/src/$PKG-$VER"
    absent "$(n1x_wake_timer_options)"
    absent "$(n1x_wake_timer_autoload)"
    absent "$(n1x_wake_timer_hook)"
    absent "$T/module/n1x_wake_timer"
    has "says so" "removed" "$(msgs)"
}
t "uninstall unloads, removes the package and the three files" uninstall_all

uninstall_other_hardware() {
    installed
    product "Some Other Laptop"
    n1x_wake_timer_uninstall
    eq "succeeds" 0 $?
    absent "$(n1x_wake_timer_hook)"
    has "removes the package" "sudo dkms remove $PKG/$VER --all" "$(calls)"
}
t "uninstall works whatever the hardware" uninstall_other_hardware

uninstall_nothing() {
    laptop
    n1x_wake_timer_uninstall
    eq "succeeds" 0 $?
    eq "runs nothing" "" "$(calls)"
    has "says so" "not installed" "$(msgs)"
}
t "uninstall with nothing installed does nothing" uninstall_nothing

uninstall_fails() {
    installed
    FAIL_ON="modprobe -r n1x_wake_timer"
    n1x_wake_timer_uninstall
    eq "won't unload" 1 $?
    lacks "package kept" "dkms remove" "$(calls)"
    installed
    : >"$CALLS"
    FAIL_ON="dkms remove*"
    n1x_wake_timer_uninstall
    eq "DKMS refuses" 1 $?
    has "says so" "could not be removed from DKMS" "$(msgs)"
    installed
    : >"$CALLS"
    DKMS_STATUS=""
    FAIL_ON="rm -f *system-sleep*"
    n1x_wake_timer_uninstall
    eq "hook stuck" 1 $?
    has "says which" "Could not remove $(n1x_wake_timer_hook)" "$(msgs)"
}
t "uninstall stops and says why when a step fails" uninstall_fails

# It must coexist with gpiolib_acpi.ignore_wake=NVDA9221:00@20 and anything
# else on the kernel command line: it never touches GRUB or the cmdline.
never_touches_cmdline() {
    laptop
    n1x_wake_timer_install
    installed
    echo "/* edited */" >>"$(DRV)/n1x_wake_timer.c"
    n1x_wake_timer_install
    n1x_wake_timer_uninstall
    local c
    c="$(calls)"
    has "it did run" "dkms build" "$c"
    lacks "no grub" "grub" "$c"
    lacks "no GRUB" "GRUB" "$c"
    lacks "no cmdline" "cmdline" "$c"
    lacks "no kernelstub" "kernelstub" "$c"
    lacks "no initramfs" "initramfs" "$c"
    c="$(grep -v '^ *#' "$ROOT/pieces/n1x-wake-timer.sh")"
    lacks "source: grub" "grub" "$c"
    lacks "source: cmdline" "cmdline" "$c"
    lacks "source: /etc/default" "/etc/default" "$c"
}
t "it never touches GRUB or the kernel command line" never_touches_cmdline

source "$(dirname "${BASH_SOURCE[0]}")/module_build.sh"
source "$(dirname "${BASH_SOURCE[0]}")/wake_timer_source_checks.sh"
finish
