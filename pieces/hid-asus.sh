# shellcheck shell=bash
# SPDX-License-Identifier: GPL-2.0-or-later
# Piece: patched hid-asus (DKMS) for the 0B05:4B42 keyboard. See
# drivers/hid-asus/README.md for what it fixes and when it can go. Sourced by
# install.sh; uses lib/common.sh.

HID_ASUS_PKG="rtx-spark-hid-asus"
HID_ASUS_ID="0B05:4B42"
# Leon's proart-p16-linux ships the same module as this DKMS package.
HID_ASUS_RIVAL="hid-asus-proart"
HID_ASUS_FILES="hid-asus.c hid-ids.h Makefile dkms.conf"
HID_ASUS_OPTIONS="options hid_asus fnlock_default=0"

hid_asus_describe() { echo "hid-asus: keyboard backlight, Fn-lock and brightness keys"; }

hid_asus_dir() { echo "$OVERLAY_ROOT/drivers/hid-asus"; }
hid_asus_src_root() { echo "${OVERLAY_USR_SRC:-/usr/src}"; }
hid_asus_conf() { echo "${OVERLAY_MODPROBE_D:-/etc/modprobe.d}/rtx-spark-overlay-hid-asus.conf"; }

hid_asus_version() {
    sed -n 's/^PACKAGE_VERSION="\(.*\)"$/\1/p' "$(hid_asus_dir)/dkms.conf"
}

# hid_asus_applies: the keyboard is present.
hid_asus_applies() {
    local dev
    for dev in "${OVERLAY_SYSFS_HID:-/sys/bus/hid/devices}"/*"$HID_ASUS_ID"*; do
        [[ -e "$dev" ]] && return 0
    done
    return 1
}

# hid_asus_dkms_versions PKG: every version of PKG that DKMS knows, one a line.
hid_asus_dkms_versions() {
    command -v dkms >/dev/null 2>&1 || return 0
    dkms status "$1" 2>/dev/null | sed -n "s#^$1/\\([^,]*\\),.*#\\1#p" | sort -u
}

# hid_asus_rival: fail when Leon's package holds hid-asus. Both install
# updates/dkms/hid-asus.ko, so they can't coexist; its files are not ours to
# remove, so say how and stop.
hid_asus_rival() {
    local v
    v="$(hid_asus_dkms_versions "$HID_ASUS_RIVAL" | tr '\n' ' ')"
    [[ -z "${v// /}" ]] && return 0
    err "$HID_ASUS_RIVAL ${v% } (LeonMarzollDev/proart-p16-linux) also provides hid-asus. Remove it first:"
    err "  sudo dkms remove $HID_ASUS_RIVAL/<version> --all; sudo rm -rf /usr/src/$HID_ASUS_RIVAL-*"
    err "  sudo rm -f /etc/modprobe.d/$HID_ASUS_RIVAL.conf"
    return 1
}

# hid_asus_current VERSION KREL: DKMS has VERSION installed for KREL, from
# sources identical to this repository's.
hid_asus_current() {
    local src f
    src="$(hid_asus_src_root)/$HID_ASUS_PKG-$1"
    dkms status "$HID_ASUS_PKG/$1" -k "$2" 2>/dev/null | grep -q ': installed' || return 1
    for f in $HID_ASUS_FILES; do
        cmp -s "$(hid_asus_dir)/$f" "$src/$f" || return 1
    done
}

# hid_asus_build VERSION KREL: replace every installed version with VERSION and
# build it for KREL.
hid_asus_build() {
    local ver="$1" krel="$2" old src f
    src="$(hid_asus_src_root)/$HID_ASUS_PKG-$ver"
    if ! command -v dkms >/dev/null 2>&1; then
        sudo apt-get install -y dkms build-essential || return 1
    fi
    for old in $(hid_asus_dkms_versions "$HID_ASUS_PKG"); do
        sudo dkms remove "$HID_ASUS_PKG/$old" --all || return 1
        sudo rm -rf "$(hid_asus_src_root)/$HID_ASUS_PKG-$old" || return 1
    done
    sudo rm -rf "$src" || return 1
    sudo install -d "$src" || return 1
    for f in $HID_ASUS_FILES; do
        sudo install -m 644 "$(hid_asus_dir)/$f" "$src/$f" || return 1
    done
    sudo dkms add "$HID_ASUS_PKG/$ver" || return 1
    sudo dkms build "$HID_ASUS_PKG/$ver" -k "$krel" || return 1
    sudo dkms install "$HID_ASUS_PKG/$ver" -k "$krel" || return 1
}

# hid_asus_options: write the module options when they differ. Returns 0 when
# the file changed, 1 when it was already right, 2 on failure.
hid_asus_options() {
    local conf
    conf="$(hid_asus_conf)"
    [[ "$(cat "$conf" 2>/dev/null)" == "$HID_ASUS_OPTIONS" ]] && return 1
    printf '%s\n' "$HID_ASUS_OPTIONS" | sudo tee "$conf" >/dev/null || return 2
}

# hid_asus_reload KREL: load the new module and let the desktop find the
# keyboard backlight. UPower and gsd-power only look for it at startup;
# gsd-power refuses a manual restart but is Restart=on-failure, so a SIGKILL
# brings it back.
hid_asus_reload() {
    sudo modprobe -r hid_asus || return 1
    sudo modprobe hid_asus || return 1
    sudo systemctl restart upower || warn "UPower did not restart; the keyboard backlight shows up after a reboot"
    systemctl --user kill -s SIGKILL org.gnome.SettingsDaemon.Power.service 2>/dev/null || true
    sudo update-initramfs -u -k "$1" || return 1
}

hid_asus_install() {
    local ver krel changed=0 rc
    ver="$(hid_asus_version)"
    krel="$(kernel_release)"
    [[ -n "$ver" ]] || { err "No PACKAGE_VERSION in $(hid_asus_dir)/dkms.conf"; return 1; }
    hid_asus_rival || return 1

    if hid_asus_current "$ver" "$krel"; then
        ok "$HID_ASUS_PKG $ver is already built for $krel"
    else
        hid_asus_build "$ver" "$krel" || { err "$HID_ASUS_PKG $ver did not build for $krel"; return 1; }
        ok "$HID_ASUS_PKG $ver built for $krel"
        changed=1
    fi

    rc=0
    hid_asus_options || rc=$?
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
