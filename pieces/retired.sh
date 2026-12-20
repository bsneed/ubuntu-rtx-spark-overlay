# shellcheck shell=bash
# SPDX-License-Identifier: GPL-2.0-or-later
# Pieces this repository no longer ships, taken off machines that still have
# them. Sourced by install.sh; uses lib/common.sh and lib/dkms.sh.
#
# hid-asus: retired for the RTX Spark Concept rc5 image, whose in-tree
# hid-asus handles the ProArt P16's Fn keys, brightness keys and keyboard
# backlight. Its sources are in git history: git show fb68537:drivers/hid-asus/

RETIRED_HID_ASUS_PKG="rtx-spark-hid-asus"

retired_hid_asus_conf() { echo "${OVERLAY_MODPROBE_D:-/etc/modprobe.d}/rtx-spark-overlay-hid-asus.conf"; }

# retired_hid_asus_present: any of the old piece is still installed.
retired_hid_asus_present() {
    [[ -n "$(dkms_versions "$RETIRED_HID_ASUS_PKG")" || -e "$(retired_hid_asus_conf)" ]]
}

# retired_check: say what retired_remove would take off; change nothing.
retired_check() {
    if retired_hid_asus_present; then
        log "remove the retired hid-asus piece (the kernel's own hid-asus takes over)"
    fi
    return 0
}

# retired_remove: take the old hid-asus off and load the kernel's own. UPower
# and gsd-power only look for the keyboard backlight at startup; gsd-power
# refuses a manual restart but is Restart=on-failure, so a SIGKILL brings it
# back. The old piece put its module into every initramfs.
retired_remove() {
    local rc=0
    retired_hid_asus_present || return 0
    log "== remove the retired hid-asus piece"
    dkms_remove_all "$RETIRED_HID_ASUS_PKG" || { err "$RETIRED_HID_ASUS_PKG could not be removed from DKMS"; return 1; }
    remove_file "$(retired_hid_asus_conf)" || rc=$?
    [[ "$rc" -eq 2 ]] && { err "Could not remove $(retired_hid_asus_conf)"; return 1; }
    # The initramfs is updated even when the reload fails, so a reboot fixes it.
    if ! sudo update-initramfs -u -k all; then
        err "update-initramfs failed; the old hid-asus stays in the initramfs until it runs"
        return 1
    fi
    if ! { sudo modprobe -r hid_asus && sudo modprobe hid_asus; }; then
        err "The kernel's hid-asus did not load; reboot to use it"
        return 1
    fi
    sudo systemctl restart upower || warn "UPower did not restart; the keyboard backlight shows up after a reboot"
    systemctl --user kill -s SIGKILL org.gnome.SettingsDaemon.Power.service 2>/dev/null || true
    ok "removed; the kernel's own hid-asus is loaded"
}
