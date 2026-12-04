#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-2.0-or-later
# pieces/hid-asus.sh: when it applies, what it builds, and what it leaves alone.
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
source "$(dirname "${BASH_SOURCE[0]}")/hid_asus_fakes.sh"

applies_with_keyboard() {
    hid_asus_sandbox
    hid_asus_applies
    eq "keyboard present" 0 $?
}
t "applies when the 0B05:4B42 keyboard is present" applies_with_keyboard

skips_without_keyboard() {
    hid_asus_sandbox
    rm -rf "$T/sysfs/"*
    mkdir -p "$T/sysfs/0003:046D:C52B.0001"
    hid_asus_applies
    eq "other keyboards only" 1 $?
    rm -rf "$T/sysfs/"*
    hid_asus_applies
    eq "no HID devices" 1 $?
}
t "skips without the keyboard" skips_without_keyboard

version_from_dkms_conf() {
    hid_asus_sandbox
    eq "repository version" "1.0" "$(hid_asus_version)"
    sed -i.bak 's/^PACKAGE_VERSION=.*/PACKAGE_VERSION="9.9"/' "$T/overlay/drivers/hid-asus/dkms.conf"
    eq "edited version" "9.9" "$(hid_asus_version)"
}
t "the version comes from dkms.conf" version_from_dkms_conf

no_version() {
    hid_asus_sandbox
    sed -i.bak '/^PACKAGE_VERSION=/d' "$T/overlay/drivers/hid-asus/dkms.conf"
    hid_asus_install
    eq "fails" 1 $?
    has "says why" "No PACKAGE_VERSION" "$(msgs)"
    eq "runs nothing" "" "$(calls)"
}
t "a dkms.conf without a version stops the install" no_version

stops_for_rival() {
    hid_asus_sandbox
    DKMS_STATUS="hid-asus-proart/1.3, 7.0.0-test, aarch64: installed"
    hid_asus_install
    eq "fails" 1 $?
    has "names the rival" "hid-asus-proart 1.3" "$(msgs)"
    has "says how to remove it" "sudo dkms remove hid-asus-proart/<version> --all" "$(msgs)"
    has "and its options" "/etc/modprobe.d/hid-asus-proart.conf" "$(msgs)"
    eq "touches nothing" "" "$(calls)"
}
t "stops when Leon's hid-asus-proart holds the module" stops_for_rival

fresh_install() {
    hid_asus_sandbox
    hid_asus_install
    eq "succeeds" 0 $?
    local src="$T/src/rtx-spark-hid-asus-1.0" f
    has "makes the source dir" "sudo install -d $src" "$(calls)"
    for f in hid-asus.c hid-ids.h Makefile dkms.conf; do
        has "copies $f" "sudo install -m 644 $T/overlay/drivers/hid-asus/$f $src/$f" "$(calls)"
    done
    has "adds" "sudo dkms add rtx-spark-hid-asus/1.0" "$(calls)"
    has "builds for the running kernel" "sudo dkms build rtx-spark-hid-asus/1.0 -k 7.0.0-test" "$(calls)"
    has "installs" "sudo dkms install rtx-spark-hid-asus/1.0 -k 7.0.0-test" "$(calls)"
    eq "options written" "options hid_asus fnlock_default=0" "$(cat "$T/modprobe.d/rtx-spark-overlay-hid-asus.conf")"
    has "unloads" "sudo modprobe -r hid_asus" "$(calls)"
    has "restarts UPower" "sudo systemctl restart upower" "$(calls)"
    has "kicks gsd-power" "systemctl --user kill -s SIGKILL org.gnome.SettingsDaemon.Power.service" "$(calls)"
    has "updates the initramfs" "sudo update-initramfs -u -k 7.0.0-test" "$(calls)"
    lacks "no apt with dkms present" "apt-get" "$(calls)"
    before "sudo dkms add" "sudo dkms build"
    before "sudo dkms build" "sudo dkms install"
    before "sudo dkms install" "sudo modprobe -r hid_asus"
    before "sudo modprobe -r hid_asus" "sudo modprobe hid_asus"
    before "sudo modprobe hid_asus" "sudo update-initramfs"
    has "reports" "hid-asus reloaded" "$(msgs)"
}
t "a fresh install builds, sets the options and reloads" fresh_install

replaces_old_version() {
    hid_asus_sandbox
    DKMS_STATUS="rtx-spark-hid-asus/0.9, 7.0.0-test, aarch64: installed
rtx-spark-hid-asus/0.9, 6.9.0-old, aarch64: installed"
    hid_asus_install
    eq "succeeds" 0 $?
    eq "removes 0.9 once" 1 "$(grep -c 'sudo dkms remove rtx-spark-hid-asus/0.9 --all' "$CALLS")"
    has "removes its source" "sudo rm -rf $T/src/rtx-spark-hid-asus-0.9" "$(calls)"
    before "sudo dkms remove" "sudo dkms add"
}
t "an older version is removed before the new one is added" replaces_old_version

already_current() {
    hid_asus_sandbox
    installed_as_built 1.0
    hid_asus_install
    eq "succeeds" 0 $?
    eq "runs nothing" "" "$(calls)"
    has "says so" "rtx-spark-hid-asus 1.0 is already built for 7.0.0-test" "$(msgs)"
}
t "nothing happens when the build and options are current" already_current

edited_source_rebuilds() {
    hid_asus_sandbox
    installed_as_built 1.0
    echo "/* edited */" >>"$T/overlay/drivers/hid-asus/hid-asus.c"
    hid_asus_install
    eq "succeeds" 0 $?
    has "rebuilds" "sudo dkms build rtx-spark-hid-asus/1.0 -k 7.0.0-test" "$(calls)"
    has "removes the stale build" "sudo dkms remove rtx-spark-hid-asus/1.0 --all" "$(calls)"
    has "reloads" "sudo modprobe hid_asus" "$(calls)"
}
t "a changed source file is rebuilt even at the same version" edited_source_rebuilds

other_kernel_rebuilds() {
    hid_asus_sandbox
    installed_as_built 1.0
    RUNNING="7.0.0-newer"
    hid_asus_install
    eq "succeeds" 0 $?
    has "builds for the new kernel" "sudo dkms build rtx-spark-hid-asus/1.0 -k 7.0.0-newer" "$(calls)"
}
t "a build for another kernel doesn't count" other_kernel_rebuilds

options_only() {
    hid_asus_sandbox
    installed_as_built 1.0
    echo "options hid_asus fnlock_default=1" >"$(hid_asus_conf)"
    hid_asus_install
    eq "succeeds" 0 $?
    lacks "no build" "dkms" "$(calls)"
    eq "options corrected" "options hid_asus fnlock_default=0" "$(cat "$(hid_asus_conf)")"
    has "reloads to apply them" "sudo modprobe hid_asus" "$(calls)"
}
t "wrong options are fixed and applied without a rebuild" options_only

build_fails() {
    hid_asus_sandbox
    FAIL_ON="dkms build*"
    hid_asus_install
    eq "fails" 1 $?
    has "says so" "rtx-spark-hid-asus 1.0 did not build for 7.0.0-test" "$(msgs)"
    lacks "no dkms install" "sudo dkms install" "$(calls)"
    lacks "no reload" "sudo modprobe" "$(calls)"
    lacks "no options" "sudo tee" "$(calls)"
    lacks "no initramfs" "update-initramfs" "$(calls)"
}
t "a failed build stops before anything is loaded" build_fails

copy_fails() {
    hid_asus_sandbox
    FAIL_ON="install -m 644 *"
    hid_asus_install
    eq "fails" 1 $?
    lacks "nothing added" "sudo dkms add" "$(calls)"
}
t "a failed copy stops before DKMS sees the package" copy_fails

options_write_fails() {
    hid_asus_sandbox
    installed_as_built 1.0
    rm -f "$(hid_asus_conf)"
    FAIL_ON="tee *"
    hid_asus_install
    eq "fails" 1 $?
    has "says so" "Could not write" "$(msgs)"
    lacks "no reload" "sudo modprobe" "$(calls)"
}
t "an options file that can't be written stops the install" options_write_fails

reload_fails() {
    hid_asus_sandbox
    FAIL_ON="modprobe -r hid_asus"
    hid_asus_install
    eq "fails" 1 $?
    has "says to reboot" "hid-asus did not reload; reboot to use it" "$(msgs)"
}
t "a module that won't unload says to reboot" reload_fails

upower_fails() {
    hid_asus_sandbox
    FAIL_ON="systemctl restart upower"
    hid_asus_install
    eq "still succeeds" 0 $?
    has "warns" "UPower did not restart" "$(msgs)"
    has "initramfs still updated" "sudo update-initramfs -u -k 7.0.0-test" "$(calls)"
}
t "UPower failing to restart only warns" upower_fails

other_kernel() {
    hid_asus_sandbox
    KREL="7.0.0-next"
    hid_asus_install
    eq "succeeds" 0 $?
    has "builds for KREL" "sudo dkms build rtx-spark-hid-asus/1.0 -k 7.0.0-next" "$(calls)"
    has "its initramfs" "sudo update-initramfs -u -k 7.0.0-next" "$(calls)"
    lacks "doesn't touch the running module" "sudo modprobe" "$(calls)"
    has "says when" "Takes effect when 7.0.0-next boots" "$(msgs)"
}
t "building for a kernel that isn't running leaves the running one alone" other_kernel

no_dkms() {
    hid_asus_sandbox
    unset -f dkms
    mkdir -p "$T/bin"
    local tool
    for tool in sed sort tr grep cmp cat head cut cp mkdir; do
        ln -s "$(command -v "$tool")" "$T/bin/$tool"
    done
    PATH="$T/bin"
    hid_asus_install
    eq "succeeds" 0 $?
    has "installs dkms first" "sudo apt-get install -y dkms build-essential" "$(calls)"
    before "apt-get install" "sudo dkms add"
}
t "dkms is installed when it's missing" no_dkms

source "$(dirname "${BASH_SOURCE[0]}")/hid_asus_source_checks.sh"
finish
