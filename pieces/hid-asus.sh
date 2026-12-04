# shellcheck shell=bash
# SPDX-License-Identifier: GPL-2.0-or-later
# Piece: patched hid-asus (DKMS) for the 0B05:4B42 keyboard. See
# drivers/hid-asus/README.md for what it fixes and when it can go. Sourced by
# install.sh; uses lib/common.sh and lib/dkms.sh.

HID_ASUS_PKG="rtx-spark-hid-asus"
HID_ASUS_ID="0B05:4B42"
# Leon's proart-p16-linux ships the same module as this DKMS package.
HID_ASUS_RIVAL="hid-asus-proart"
HID_ASUS_FILES="hid-asus.c hid-ids.h Makefile dkms.conf"

hid_asus_describe() { echo "hid-asus: keyboard backlight, Fn-lock and brightness keys"; }

hid_asus_dir() { echo "$OVERLAY_ROOT/drivers/hid-asus"; }
hid_asus_conf() { echo "${OVERLAY_MODPROBE_D:-/etc/modprobe.d}/rtx-spark-overlay-hid-asus.conf"; }
hid_asus_version() { dkms_conf_version "$(hid_asus_dir)"; }

# hid_asus_applies: the keyboard is present.
hid_asus_applies() {
    local dev
    for dev in "${OVERLAY_SYSFS_HID:-/sys/bus/hid/devices}"/*"$HID_ASUS_ID"*; do
        [[ -e "$dev" ]] && return 0
    done
    return 1
}

# hid_asus_rival: fail when Leon's package holds hid-asus. Both install
# updates/dkms/hid-asus.ko, so they can't coexist; its files are not ours to
# remove, so say how and stop.
hid_asus_rival() {
    local v
    v="$(dkms_versions "$HID_ASUS_RIVAL" | tr '\n' ' ')"
    [[ -z "${v// /}" ]] && return 0
    err "$HID_ASUS_RIVAL ${v% } (LeonMarzollDev/proart-p16-linux) also provides hid-asus. Remove it first:"
    err "  sudo dkms remove $HID_ASUS_RIVAL/<version> --all; sudo rm -rf /usr/src/$HID_ASUS_RIVAL-*"
    err "  sudo rm -f /etc/modprobe.d/$HID_ASUS_RIVAL.conf"
    return 1
}

# hid_asus_reload KREL: load whichever hid-asus is now installed and let the
# desktop find the keyboard backlight. UPower and gsd-power only look for it
# at startup; gsd-power refuses a manual restart but is Restart=on-failure, so
# a SIGKILL brings it back. KREL is the initramfs to update, or "all".
hid_asus_reload() {
    sudo modprobe -r hid_asus || return 1
    sudo modprobe hid_asus || return 1
    sudo systemctl restart upower || warn "UPower did not restart; the keyboard backlight shows up after a reboot"
    systemctl --user kill -s SIGKILL org.gnome.SettingsDaemon.Power.service 2>/dev/null || true
    sudo update-initramfs -u -k "$1" || return 1
}

hid_asus_install() {
    local ver krel changed=0 rc=0
    ver="$(hid_asus_version)"
    krel="$(kernel_release)"
    [[ -n "$ver" ]] || { err "No PACKAGE_VERSION in $(hid_asus_dir)/dkms.conf"; return 1; }
    hid_asus_rival || return 1

    # shellcheck disable=SC2086  # the file list splits on purpose
    if dkms_current "$HID_ASUS_PKG" "$ver" "$krel" "$(hid_asus_dir)" $HID_ASUS_FILES; then
        ok "$HID_ASUS_PKG $ver is already built for $krel"
    elif dkms_build "$HID_ASUS_PKG" "$ver" "$krel" "$(hid_asus_dir)" $HID_ASUS_FILES; then
        ok "$HID_ASUS_PKG $ver built for $krel"
        changed=1
    else
        err "$HID_ASUS_PKG $ver did not build for $krel"
        return 1
    fi

    install_file "$(hid_asus_dir)/hid-asus.conf" "$(hid_asus_conf)" || rc=$?
    case "$rc" in
        0) changed=1 ;;
        2) err "Could not write $(hid_asus_conf)"; return 1 ;;
    esac

    [[ "$changed" -eq 1 ]] || return 0
    if [[ "$krel" != "$(uname -r)" ]]; then
        sudo update-initramfs -u -k "$krel" || return 1
        ok "Takes effect when $krel boots"
        return 0
    fi
    hid_asus_reload "$krel" || { err "hid-asus did not reload; reboot to use it"; return 1; }
    ok "hid-asus reloaded"
}

# hid_asus_uninstall: back to the kernel's own hid-asus.
hid_asus_uninstall() {
    local changed=0 rc=0
    if [[ -n "$(dkms_versions "$HID_ASUS_PKG")" ]]; then
        dkms_remove_all "$HID_ASUS_PKG" || { err "$HID_ASUS_PKG could not be removed from DKMS"; return 1; }
        changed=1
    fi
    remove_file "$(hid_asus_conf)" || rc=$?
    case "$rc" in
        0) changed=1 ;;
        2) err "Could not remove $(hid_asus_conf)"; return 1 ;;
    esac

    if [[ "$changed" -eq 0 ]]; then
        ok "not installed"
        return 0
    fi
    hid_asus_reload all || { err "The kernel's hid-asus did not load; reboot to use it"; return 1; }
    ok "removed; the kernel's own hid-asus is loaded"
}
