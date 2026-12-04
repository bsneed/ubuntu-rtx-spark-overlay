#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-2.0-or-later
# pieces/hid-asus.sh: when it applies, what it installs and removes.
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
source "$(dirname "${BASH_SOURCE[0]}")/fakes.sh"

CONF_TEXT="options hid_asus fnlock_default=0"

keyboard() {
    sandbox
    mkdir -p "$T/hid/0018:0B05:4B42.0004"
}

# As installed: DKMS has 1.0 for the running kernel and the options are set.
installed() {
    keyboard
    # shellcheck disable=SC2086
    built rtx-spark-hid-asus 1.0 "$T/overlay/drivers/hid-asus" $HID_ASUS_FILES
    echo "$CONF_TEXT" >"$(hid_asus_conf)"
}

applies() {
    keyboard
    hid_asus_applies
    eq "keyboard present" 0 $?
    rm -rf "$T/hid/"*
    mkdir -p "$T/hid/0003:046D:C52B.0001"
    hid_asus_applies
    eq "other keyboards only" 1 $?
    rm -rf "$T/hid/"*
    hid_asus_applies
    eq "no HID devices" 1 $?
}
t "applies only with the 0B05:4B42 keyboard" applies

no_version() {
    keyboard
    sed -i.bak '/^PACKAGE_VERSION=/d' "$T/overlay/drivers/hid-asus/dkms.conf"
    hid_asus_install
    eq "fails" 1 $?
    has "says why" "No PACKAGE_VERSION" "$(msgs)"
    eq "runs nothing" "" "$(calls)"
}
t "a dkms.conf without a version stops the install" no_version

stops_for_rival() {
    keyboard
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
    keyboard
    hid_asus_install
    eq "succeeds" 0 $?
    has "builds for the running kernel" "sudo dkms build rtx-spark-hid-asus/1.0 -k 7.0.0-test" "$(calls)"
    exists "$T/src/rtx-spark-hid-asus-1.0/hid-asus.c"
    eq "options written" "$CONF_TEXT" "$(cat "$(hid_asus_conf)")"
    has "restarts UPower" "sudo systemctl restart upower" "$(calls)"
    has "kicks gsd-power" "systemctl --user kill -s SIGKILL org.gnome.SettingsDaemon.Power.service" "$(calls)"
    before "sudo dkms install" "sudo modprobe -r hid_asus"
    before "sudo modprobe -r hid_asus" "sudo modprobe hid_asus"
    before "sudo modprobe hid_asus" "sudo update-initramfs -u -k 7.0.0-test"
    has "reports" "hid-asus reloaded" "$(msgs)"
}
t "a fresh install builds, sets the options and reloads" fresh_install

already_current() {
    installed
    hid_asus_install
    eq "succeeds" 0 $?
    eq "runs nothing" "" "$(calls)"
    has "says so" "rtx-spark-hid-asus 1.0 is already built for 7.0.0-test" "$(msgs)"
}
t "nothing happens when the build and options are current" already_current

edited_source_rebuilds() {
    installed
    echo "/* edited */" >>"$T/overlay/drivers/hid-asus/hid-asus.c"
    hid_asus_install
    eq "succeeds" 0 $?
    has "rebuilds" "sudo dkms build rtx-spark-hid-asus/1.0 -k 7.0.0-test" "$(calls)"
    has "reloads" "sudo modprobe hid_asus" "$(calls)"
}
t "a changed source file is rebuilt even at the same version" edited_source_rebuilds

new_kernel_rebuilds() {
    installed
    RUNNING="7.0.0-newer"
    hid_asus_install
    eq "succeeds" 0 $?
    has "builds for the new kernel" "sudo dkms build rtx-spark-hid-asus/1.0 -k 7.0.0-newer" "$(calls)"
}
t "a build for another kernel doesn't count" new_kernel_rebuilds

options_only() {
    installed
    echo "options hid_asus fnlock_default=1" >"$(hid_asus_conf)"
    hid_asus_install
    eq "succeeds" 0 $?
    lacks "no build" "dkms" "$(calls)"
    eq "options corrected" "$CONF_TEXT" "$(cat "$(hid_asus_conf)")"
    has "reloads to apply them" "sudo modprobe hid_asus" "$(calls)"
}
t "wrong options are fixed and applied without a rebuild" options_only

build_fails() {
    keyboard
    FAIL_ON="dkms build*"
    hid_asus_install
    eq "fails" 1 $?
    has "says so" "rtx-spark-hid-asus 1.0 did not build for 7.0.0-test" "$(msgs)"
    lacks "no reload" "sudo modprobe" "$(calls)"
    absent "$(hid_asus_conf)"
    lacks "no initramfs" "update-initramfs" "$(calls)"
}
t "a failed build stops before anything is loaded" build_fails

options_write_fails() {
    installed
    rm -f "$(hid_asus_conf)"
    FAIL_ON="install -m 644 *"
    hid_asus_install
    eq "fails" 1 $?
    has "says so" "Could not write" "$(msgs)"
    lacks "no reload" "sudo modprobe" "$(calls)"
}
t "an options file that can't be written stops the install" options_write_fails

reload_fails() {
    keyboard
    FAIL_ON="modprobe -r hid_asus"
    hid_asus_install
    eq "fails" 1 $?
    has "says to reboot" "hid-asus did not reload; reboot to use it" "$(msgs)"
}
t "a module that won't unload says to reboot" reload_fails

upower_fails() {
    keyboard
    FAIL_ON="systemctl restart upower"
    hid_asus_install
    eq "still succeeds" 0 $?
    has "warns" "UPower did not restart" "$(msgs)"
    has "initramfs still updated" "sudo update-initramfs -u -k 7.0.0-test" "$(calls)"
}
t "UPower failing to restart only warns" upower_fails

other_kernel() {
    keyboard
    KREL="7.0.0-next"
    hid_asus_install
    eq "succeeds" 0 $?
    has "builds for KREL" "sudo dkms build rtx-spark-hid-asus/1.0 -k 7.0.0-next" "$(calls)"
    has "its initramfs" "sudo update-initramfs -u -k 7.0.0-next" "$(calls)"
    lacks "doesn't touch the running module" "sudo modprobe" "$(calls)"
    has "says when" "Takes effect when 7.0.0-next boots" "$(msgs)"
}
t "building for a kernel that isn't running leaves the running one alone" other_kernel

uninstall_all() {
    installed
    hid_asus_uninstall
    eq "succeeds" 0 $?
    has "removes the package" "sudo dkms remove rtx-spark-hid-asus/1.0 --all" "$(calls)"
    absent "$T/src/rtx-spark-hid-asus-1.0"
    absent "$(hid_asus_conf)"
    before "sudo dkms remove" "sudo modprobe -r hid_asus"
    before "sudo modprobe -r hid_asus" "sudo modprobe hid_asus"
    has "every initramfs" "sudo update-initramfs -u -k all" "$(calls)"
    has "says so" "the kernel's own hid-asus is loaded" "$(msgs)"
}
t "uninstall removes the package and options and loads the stock module" uninstall_all

uninstall_nothing() {
    keyboard
    hid_asus_uninstall
    eq "succeeds" 0 $?
    eq "runs nothing" "" "$(calls)"
    has "says so" "not installed" "$(msgs)"
}
t "uninstall with nothing installed does nothing" uninstall_nothing

uninstall_options_only() {
    keyboard
    echo "$CONF_TEXT" >"$(hid_asus_conf)"
    hid_asus_uninstall
    eq "succeeds" 0 $?
    absent "$(hid_asus_conf)"
    lacks "no DKMS work" "dkms" "$(calls)"
    has "reloads without the options" "sudo modprobe hid_asus" "$(calls)"
}
t "uninstall removes a leftover options file" uninstall_options_only

uninstall_fails() {
    installed
    FAIL_ON="dkms remove*"
    hid_asus_uninstall
    eq "DKMS refuses" 1 $?
    lacks "no reload" "sudo modprobe" "$(calls)"
    installed
    : >"$CALLS"
    DKMS_STATUS=""
    FAIL_ON="rm -f *"
    hid_asus_uninstall
    eq "options stuck" 1 $?
    has "says which" "Could not remove" "$(msgs)"
    installed
    : >"$CALLS"
    FAIL_ON="modprobe hid_asus"
    hid_asus_uninstall
    eq "stock module won't load" 1 $?
    has "says to reboot" "reboot to use it" "$(msgs)"
}
t "uninstall stops and says why when a step fails" uninstall_fails

source "$(dirname "${BASH_SOURCE[0]}")/hid_asus_source_checks.sh"
finish
