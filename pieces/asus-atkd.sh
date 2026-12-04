# shellcheck shell=bash
# SPDX-License-Identifier: GPL-2.0-or-later
# Piece: asus-atkd (DKMS), fan modes as a platform profile and the battery
# charge limit, through the firmware's \_SB.ATKD.WMNB. See
# drivers/asus-atkd/README.md. Sourced by install.sh; uses lib/common.sh and
# lib/dkms.sh.

ASUS_ATKD_PKG="rtx-spark-asus-atkd"
ASUS_ATKD_MODULE="asus_atkd"
ASUS_ATKD_NAME="asus-atkd"
ASUS_ATKD_FILES="atkd_main.c atkd_charge.c atkd.h atkd_logic.h Makefile dkms.conf"
ASUS_ATKD_RULE="61-rtx-spark-overlay-battery.rules"

asus_atkd_describe() { echo "asus-atkd: power modes (fan) and battery charge limit"; }

asus_atkd_dir() { echo "$OVERLAY_ROOT/drivers/asus-atkd"; }
asus_atkd_version() { dkms_conf_version "$(asus_atkd_dir)"; }
asus_atkd_rule() { echo "${OVERLAY_UDEV_RULES_D:-/etc/udev/rules.d}/$ASUS_ATKD_RULE"; }
asus_atkd_loaded() { [[ -d "${OVERLAY_SYSFS_MODULE:-/sys/module}/$ASUS_ATKD_MODULE" ]]; }

# asus_atkd_applies: the firmware has the ATKD device.
asus_atkd_applies() {
    local dev
    for dev in "${OVERLAY_SYSFS_ACPI:-/sys/bus/acpi/devices}"/PNP0C14:*; do
        [[ "$(cat "$dev/path" 2>/dev/null)" == '\_SB_.ATKD' ]] && return 0
    done
    return 1
}

# asus_atkd_profiles: the names of the registered platform profile handlers.
asus_atkd_profiles() {
    local p
    for p in "${OVERLAY_SYSFS_PROFILES:-/sys/class/platform-profile}"/*; do
        [[ -e "$p/name" ]] && cat "$p/name"
    done
    return 0
}

# asus_atkd_covered: print the handler that already provides fan modes, if
# one that isn't ours does (asus-wmi once it runs on arm64, for instance).
asus_atkd_covered() {
    asus_atkd_profiles | grep -v -x -m1 "$ASUS_ATKD_NAME"
}

asus_atkd_registered() {
    asus_atkd_profiles | grep -q -x "$ASUS_ATKD_NAME"
}

# asus_atkd_load: (re)load the module and make sure it registered.
asus_atkd_load() {
    if asus_atkd_loaded; then
        sudo modprobe -r "$ASUS_ATKD_MODULE" || return 1
    fi
    sudo modprobe "$ASUS_ATKD_MODULE" || return 1
    if ! asus_atkd_registered; then
        err "$ASUS_ATKD_NAME loaded but registered no power modes; see: sudo dmesg | grep $ASUS_ATKD_NAME"
        return 1
    fi
    sudo systemctl try-restart power-profiles-daemon ||
        warn "power-profiles-daemon did not restart; GNOME's power modes switch over after a reboot"
}

asus_atkd_install() {
    local ver krel other built=0 rule=0 rc=0
    ver="$(asus_atkd_version)"
    krel="$(kernel_release)"
    [[ -n "$ver" ]] || { err "No PACKAGE_VERSION in $(asus_atkd_dir)/dkms.conf"; return 1; }
    if other="$(asus_atkd_covered)"; then
        ok "power modes already come from $other; nothing to do"
        return 0
    fi

    # shellcheck disable=SC2086  # the file list splits on purpose
    if dkms_current "$ASUS_ATKD_PKG" "$ver" "$krel" "$(asus_atkd_dir)" $ASUS_ATKD_FILES; then
        ok "$ASUS_ATKD_PKG $ver is already built for $krel"
    elif dkms_build "$ASUS_ATKD_PKG" "$ver" "$krel" "$(asus_atkd_dir)" $ASUS_ATKD_FILES; then
        ok "$ASUS_ATKD_PKG $ver built for $krel"
        built=1
    else
        err "$ASUS_ATKD_PKG $ver did not build for $krel"
        return 1
    fi

    install_file "$(asus_atkd_dir)/$ASUS_ATKD_RULE" "$(asus_atkd_rule)" || rc=$?
    case "$rc" in
        0) rule=1; sudo udevadm control --reload || warn "udev did not reload its rules" ;;
        2) err "Could not write $(asus_atkd_rule)"; return 1 ;;
    esac

    if [[ "$krel" != "$(uname -r)" ]]; then
        ok "Takes effect when $krel boots"
        return 0
    fi
    if [[ "$built" -eq 1 ]] || ! asus_atkd_loaded; then
        asus_atkd_load || return 1
        ok "$ASUS_ATKD_NAME loaded"
        rule=1
    fi
    if [[ "$rule" -eq 1 ]]; then
        asus_atkd_refresh_battery
    fi
}

# asus_atkd_refresh_battery: have udev re-read the battery, then restart
# UPower, which only checks for a charge limit when it starts.
asus_atkd_refresh_battery() {
    sudo udevadm trigger --action=change --subsystem-match=power_supply ||
        warn "udev did not re-read the battery; the charge limit shows in GNOME after a reboot"
    sudo systemctl try-restart upower ||
        warn "UPower did not restart; the charge limit shows in GNOME after a reboot"
}

asus_atkd_uninstall() {
    local changed=0 rc=0
    if asus_atkd_loaded; then
        sudo modprobe -r "$ASUS_ATKD_MODULE" || { err "$ASUS_ATKD_MODULE would not unload"; return 1; }
        changed=1
    fi
    if [[ -n "$(dkms_versions "$ASUS_ATKD_PKG")" ]]; then
        dkms_remove_all "$ASUS_ATKD_PKG" || { err "$ASUS_ATKD_PKG could not be removed from DKMS"; return 1; }
        changed=1
    fi
    remove_file "$(asus_atkd_rule)" || rc=$?
    case "$rc" in
        0) changed=1; sudo udevadm control --reload || warn "udev did not reload its rules" ;;
        2) err "Could not remove $(asus_atkd_rule)"; return 1 ;;
    esac

    if [[ "$changed" -eq 0 ]]; then
        ok "not installed"
        return 0
    fi
    sudo systemctl try-restart power-profiles-daemon || warn "power-profiles-daemon did not restart"
    sudo systemctl try-restart upower || warn "UPower did not restart"
    ok "removed"
}
