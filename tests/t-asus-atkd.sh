#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-2.0-or-later
# pieces/asus-atkd.sh: when it applies, what it installs and removes.
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
source "$(dirname "${BASH_SOURCE[0]}")/fakes.sh"

PKG="rtx-spark-asus-atkd"
load lib/dkms.sh
VER="$(dkms_conf_version "$ROOT/drivers/asus-atkd")"
[[ -n "$VER" ]] || {
    echo "no PACKAGE_VERSION in drivers/asus-atkd/dkms.conf"
    rm -rf "$SUITE_TMP"
    exit 1
}

# acpi_device N PATH: a PNP0C14 device at an ACPI path.
acpi_device() {
    mkdir -p "$T/acpi/PNP0C14:$1"
    printf '%s\n' "$2" >"$T/acpi/PNP0C14:$1/path"
}

laptop() {
    sandbox
    acpi_device 00 '\_SB_.AMW1'
    acpi_device 01 '\_SB_.ATKD'
}

# As installed and loaded.
installed() {
    laptop
    # shellcheck disable=SC2086
    built "$PKG" "$VER" "$T/overlay/drivers/asus-atkd" $ASUS_ATKD_FILES
    cp "$T/overlay/drivers/asus-atkd/$ASUS_ATKD_RULE" "$(asus_atkd_rule)"
    mkdir -p "$T/module/asus_atkd"
    profile asus-atkd 9
}

applies() {
    laptop
    asus_atkd_applies
    eq "ATKD present" 0 $?
    rm -rf "$T/acpi/PNP0C14:01"
    asus_atkd_applies
    eq "another WMI device only" 1 $?
    rm -rf "$T/acpi/"*
    asus_atkd_applies
    eq "no WMI devices" 1 $?
}
t "applies only where the firmware has \\_SB.ATKD" applies

fresh_install() {
    laptop
    asus_atkd_install
    eq "succeeds" 0 $?
    has "builds" "sudo dkms build $PKG/$VER -k 7.0.0-test" "$(calls)"
    exists "$T/src/$PKG-$VER/atkd_logic.h"
    exists "$(asus_atkd_rule)"
    has "reloads udev rules" "sudo udevadm control --reload" "$(calls)"
    has "loads the module" "sudo modprobe asus_atkd" "$(calls)"
    lacks "nothing to unload first" "modprobe -r" "$(calls)"
    has "restarts power-profiles-daemon" "sudo systemctl try-restart power-profiles-daemon" "$(calls)"
    has "re-reads the battery" "sudo udevadm trigger --action=change --subsystem-match=power_supply" "$(calls)"
    before "sudo dkms install" "sudo modprobe asus_atkd"
    before "sudo modprobe asus_atkd" "sudo udevadm trigger"
    before "sudo udevadm trigger" "sudo systemctl try-restart upower"
    lacks "no initramfs" "update-initramfs" "$(calls)"
    has "says so" "asus-atkd loaded" "$(msgs)"
}
t "a fresh install builds, adds the udev rule and loads the module" fresh_install

already_current() {
    installed
    asus_atkd_install
    eq "succeeds" 0 $?
    eq "runs nothing" "" "$(calls)"
    has "says so" "$PKG $VER is already built for 7.0.0-test" "$(msgs)"
}
t "nothing happens when it's built, ruled and loaded" already_current

not_loaded() {
    installed
    rm -rf "$T/module/asus_atkd" "$T/profiles/"*
    asus_atkd_install
    eq "succeeds" 0 $?
    lacks "no rebuild" "dkms" "$(calls)"
    has "loads it" "sudo modprobe asus_atkd" "$(calls)"
}
t "a built but unloaded module is loaded" not_loaded

rebuild_reloads() {
    installed
    echo "/* edited */" >>"$T/overlay/drivers/asus-atkd/atkd_main.c"
    asus_atkd_install
    eq "succeeds" 0 $?
    has "rebuilds" "sudo dkms build $PKG/$VER" "$(calls)"
    before "sudo modprobe -r asus_atkd" "sudo modprobe asus_atkd"
    lacks "rule untouched" "udevadm control" "$(calls)"
}
t "a rebuild unloads the old module and loads the new one" rebuild_reloads

rule_only() {
    installed
    echo "# old" >"$(asus_atkd_rule)"
    asus_atkd_install
    eq "succeeds" 0 $?
    lacks "no reload of the module" "modprobe" "$(calls)"
    has "reloads udev rules" "sudo udevadm control --reload" "$(calls)"
    has "re-reads the battery" "sudo udevadm trigger" "$(calls)"
    has "restarts UPower" "sudo systemctl try-restart upower" "$(calls)"
    eq "rule replaced" "" "$(diff "$T/overlay/drivers/asus-atkd/$ASUS_ATKD_RULE" "$(asus_atkd_rule)")"
}
t "a stale udev rule is replaced and applied" rule_only

covered_by_other() {
    laptop
    profile asus-nb-wmi 0
    asus_atkd_install
    eq "succeeds" 0 $?
    eq "installs nothing" "" "$(calls)"
    has "names who" "power modes already come from asus-nb-wmi" "$(msgs)"
}
t "skips when another driver already provides power modes" covered_by_other

ours_isnt_other() {
    installed
    asus_atkd_install
    lacks "its own profile doesn't count" "already come from" "$(msgs)"
}
t "its own platform profile doesn't count as someone else's" ours_isnt_other

# install.sh runs with pipefail; a handler list whose last entry has no name
# must still report the handler before it.
covered_with_pipefail() {
    laptop
    profile asus-nb-wmi 0
    mkdir -p "$T/profiles/platform-profile-1"
    set -o pipefail
    eq "names it" "asus-nb-wmi" "$(asus_atkd_covered)"
    asus_atkd_covered >/dev/null
    eq "and says so" 0 $?
    set +o pipefail
}
t "another handler is found under pipefail" covered_with_pipefail

registers_nothing() {
    laptop
    REGISTERS=0
    asus_atkd_install
    eq "fails" 1 $?
    has "says where to look" "registered no power modes; see: sudo dmesg | grep asus-atkd" "$(msgs)"
    lacks "no daemon restart" "power-profiles-daemon" "$(calls)"
}
t "a module that loads but registers nothing is an error" registers_nothing

build_fails() {
    laptop
    FAIL_ON="dkms build*"
    asus_atkd_install
    eq "fails" 1 $?
    has "says so" "$PKG $VER did not build for 7.0.0-test" "$(msgs)"
    lacks "nothing loaded" "modprobe" "$(calls)"
    absent "$(asus_atkd_rule)"
}
t "a failed build stops before anything is loaded" build_fails

rule_write_fails() {
    laptop
    FAIL_ON="install -m 644 */rules.d/*"
    asus_atkd_install
    eq "fails" 1 $?
    has "says so" "Could not write" "$(msgs)"
    lacks "nothing loaded" "modprobe" "$(calls)"
}
t "a udev rule that can't be written stops the install" rule_write_fails

load_fails() {
    laptop
    FAIL_ON="modprobe asus_atkd"
    asus_atkd_install
    eq "fails" 1 $?
    lacks "no daemon restart" "power-profiles-daemon" "$(calls)"
}
t "a module that won't load fails the install" load_fails

daemon_warns() {
    laptop
    FAIL_ON="systemctl try-restart power-profiles-daemon"
    asus_atkd_install
    eq "still succeeds" 0 $?
    has "warns" "power-profiles-daemon did not restart" "$(msgs)"
}
t "power-profiles-daemon failing to restart only warns" daemon_warns

battery_refresh_warns() {
    laptop
    FAIL_ON="udevadm trigger*"
    asus_atkd_install
    eq "udev: still succeeds" 0 $?
    has "udev: warns" "udev did not re-read the battery" "$(msgs)"
    has "udev: UPower still restarted" "sudo systemctl try-restart upower" "$(calls)"
    laptop
    : >"$CALLS"
    FAIL_ON="systemctl try-restart upower"
    asus_atkd_install
    eq "UPower: still succeeds" 0 $?
    has "UPower: warns" "UPower did not restart" "$(msgs)"
}
t "udev or UPower failing to pick up the battery only warns" battery_refresh_warns

other_kernel() {
    laptop
    KREL="7.0.0-next"
    asus_atkd_install
    eq "succeeds" 0 $?
    has "builds for KREL" "sudo dkms build $PKG/$VER -k 7.0.0-next" "$(calls)"
    lacks "doesn't load into the running kernel" "modprobe" "$(calls)"
    has "says when" "Takes effect when 7.0.0-next boots" "$(msgs)"
}
t "building for a kernel that isn't running leaves the running one alone" other_kernel

uninstall_all() {
    installed
    asus_atkd_uninstall
    eq "succeeds" 0 $?
    before "sudo modprobe -r asus_atkd" "sudo dkms remove $PKG/$VER --all"
    absent "$T/src/$PKG-$VER"
    absent "$(asus_atkd_rule)"
    has "reloads udev rules" "sudo udevadm control --reload" "$(calls)"
    has "restarts power-profiles-daemon" "sudo systemctl try-restart power-profiles-daemon" "$(calls)"
    has "restarts UPower" "sudo systemctl try-restart upower" "$(calls)"
    has "says so" "removed" "$(msgs)"
}
t "uninstall unloads, removes the package and the rule" uninstall_all

uninstall_nothing() {
    laptop
    asus_atkd_uninstall
    eq "succeeds" 0 $?
    eq "runs nothing" "" "$(calls)"
    has "says so" "not installed" "$(msgs)"
}
t "uninstall with nothing installed does nothing" uninstall_nothing

uninstall_fails() {
    installed
    FAIL_ON="modprobe -r asus_atkd"
    asus_atkd_uninstall
    eq "won't unload" 1 $?
    lacks "package kept" "dkms remove" "$(calls)"
    installed
    : >"$CALLS"
    FAIL_ON="dkms remove*"
    asus_atkd_uninstall
    eq "DKMS refuses" 1 $?
    installed
    : >"$CALLS"
    DKMS_STATUS=""
    FAIL_ON="rm -f *"
    asus_atkd_uninstall
    eq "rule stuck" 1 $?
    has "says which" "Could not remove" "$(msgs)"
}
t "uninstall stops and says why when a step fails" uninstall_fails

source "$(dirname "${BASH_SOURCE[0]}")/module_build.sh"
source "$(dirname "${BASH_SOURCE[0]}")/atkd_source_checks.sh"
finish
