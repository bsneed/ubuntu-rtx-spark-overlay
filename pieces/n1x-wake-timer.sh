# shellcheck shell=bash
# SPDX-License-Identifier: GPL-2.0-or-later
# Piece: n1x-wake-timer (DKMS), a timer that wakes the laptop from s2idle
# every two hours so a long sleep can resume, and a sleep hook that suspends
# it again. See drivers/n1x-wake-timer/README.md. Sourced by install.sh; uses
# lib/common.sh and lib/dkms.sh.

N1X_WAKE_TIMER_PKG="rtx-spark-n1x-wake-timer"
N1X_WAKE_TIMER_MODULE="n1x_wake_timer"
N1X_WAKE_TIMER_PERIOD="7200"
N1X_WAKE_TIMER_FILES="n1x_wake_timer.c Makefile dkms.conf"
# The module's own dmi_match strings; dmi_match compares the whole name.
N1X_WAKE_TIMER_PRODUCTS="ProArt P16 H7607BA
83N7"
# Upstream's own install (amurgola/yoga-9-16n1x11-linux): its DKMS package
# and the files hw/waketimer/install.sh writes.
N1X_WAKE_TIMER_RIVAL="n1x-83n7"

n1x_wake_timer_describe() { echo "n1x-wake-timer: resume from long sleeps"; }

n1x_wake_timer_dir() { echo "$OVERLAY_ROOT/drivers/n1x-wake-timer"; }
n1x_wake_timer_version() { dkms_conf_version "$(n1x_wake_timer_dir)"; }
n1x_wake_timer_options() { echo "${OVERLAY_MODPROBE_D:-/etc/modprobe.d}/rtx-spark-overlay-n1x-wake-timer.conf"; }
n1x_wake_timer_autoload() { echo "${OVERLAY_MODULES_LOAD_D:-/etc/modules-load.d}/rtx-spark-overlay-n1x-wake-timer.conf"; }
n1x_wake_timer_hook() { echo "${OVERLAY_SYSTEM_SLEEP:-/usr/lib/systemd/system-sleep}/rtx-spark-overlay-n1x-wake-timer"; }
n1x_wake_timer_sysfs() { echo "${OVERLAY_SYSFS_MODULE:-/sys/module}/$N1X_WAKE_TIMER_MODULE"; }
n1x_wake_timer_loaded() { [[ -d "$(n1x_wake_timer_sysfs)" ]]; }

# n1x_wake_timer_applies: the DMI product name is exactly one the module
# binds on.
n1x_wake_timer_applies() {
    local name want
    name="$(cat "${OVERLAY_SYSFS_DMI:-/sys/class/dmi/id}/product_name" 2>/dev/null)" || return 1
    [[ -n "$name" ]] || return 1
    while IFS= read -r want; do
        [[ "$name" == "$want" ]] && return 0
    done <<<"$N1X_WAKE_TIMER_PRODUCTS"
    return 1
}

# n1x_wake_timer_rival: fail when upstream's own install is there. Two sleep
# hooks would each suspend the laptop again after a timer wake; its files are
# not ours to remove, so say how and stop.
n1x_wake_timer_rival() {
    local v found="" f
    local files="${OVERLAY_MODULES_LOAD_D:-/etc/modules-load.d}/n1x-wake-timer.conf
${OVERLAY_MODPROBE_D:-/etc/modprobe.d}/n1x-wake-timer.conf
${OVERLAY_SYSTEM_SLEEP:-/usr/lib/systemd/system-sleep}/n1x-wake-timer"
    v="$(dkms_versions "$N1X_WAKE_TIMER_RIVAL" | tr '\n' ' ')"
    while IFS= read -r f; do
        [[ -e "$f" ]] && found="$found $f"
    done <<<"$files"
    [[ -z "${v// /}" && -z "$found" ]] && return 0
    err "The wake timer from amurgola/yoga-9-16n1x11-linux is already installed. Remove it first:"
    if [[ -n "${v// /}" ]]; then
        err "  sudo dkms remove $N1X_WAKE_TIMER_RIVAL/<version> --all; sudo rm -rf /usr/src/$N1X_WAKE_TIMER_RIVAL-*  (found ${v% })"
        err "  (that package also builds that repository's camera and LED modules)"
    fi
    if [[ -n "$found" ]]; then
        err "  sudo rm -f$found"
    fi
    return 1
}

# n1x_wake_timer_load: (re)load the module and check it took the period.
n1x_wake_timer_load() {
    local period=""
    if n1x_wake_timer_loaded; then
        sudo modprobe -r "$N1X_WAKE_TIMER_MODULE" || return 1
    fi
    sudo modprobe "$N1X_WAKE_TIMER_MODULE" || return 1
    period="$(cat "$(n1x_wake_timer_sysfs)/parameters/period" 2>/dev/null)"
    if [[ "$period" != "$N1X_WAKE_TIMER_PERIOD" ]]; then
        err "$N1X_WAKE_TIMER_MODULE loaded with period '${period}', not $N1X_WAKE_TIMER_PERIOD"
        return 1
    fi
}

# n1x_wake_timer_put SRC DEST [MODE]: install_file, and say when it fails.
# Returns 0 when DEST changed, 1 when it was the same, 2 on failure.
n1x_wake_timer_put() {
    local rc=0
    install_file "$(n1x_wake_timer_dir)/$1" "$2" ${3:+"$3"} || rc=$?
    [[ "$rc" -eq 2 ]] && err "Could not write $2"
    return "$rc"
}

n1x_wake_timer_install() {
    local ver krel changed=0 rc
    ver="$(n1x_wake_timer_version)"
    krel="$(kernel_release)"
    [[ -n "$ver" ]] || { err "No PACKAGE_VERSION in $(n1x_wake_timer_dir)/dkms.conf"; return 1; }
    n1x_wake_timer_rival || return 1

    # shellcheck disable=SC2086  # the file list splits on purpose
    if dkms_current "$N1X_WAKE_TIMER_PKG" "$ver" "$krel" "$(n1x_wake_timer_dir)" $N1X_WAKE_TIMER_FILES; then
        ok "$N1X_WAKE_TIMER_PKG $ver is already built for $krel"
    elif dkms_build "$N1X_WAKE_TIMER_PKG" "$ver" "$krel" "$(n1x_wake_timer_dir)" $N1X_WAKE_TIMER_FILES; then
        ok "$N1X_WAKE_TIMER_PKG $ver built for $krel"
        changed=1
    else
        err "$N1X_WAKE_TIMER_PKG $ver did not build for $krel"
        return 1
    fi

    rc=0; n1x_wake_timer_put n1x-wake-timer-options.conf "$(n1x_wake_timer_options)" || rc=$?
    case "$rc" in 0) changed=1 ;; 2) return 1 ;; esac
    rc=0; n1x_wake_timer_put n1x-wake-timer-load.conf "$(n1x_wake_timer_autoload)" || rc=$?
    case "$rc" in 0) changed=1 ;; 2) return 1 ;; esac
    rc=0; n1x_wake_timer_put n1x-wake-timer.sleep "$(n1x_wake_timer_hook)" 755 || rc=$?
    case "$rc" in 0) changed=1 ;; 2) return 1 ;; esac

    if [[ "$krel" != "$(uname -r)" ]]; then
        ok "Takes effect when $krel boots"
        return 0
    fi
    if [[ "$changed" -eq 1 ]] || ! n1x_wake_timer_loaded; then
        if ! n1x_wake_timer_load; then
            err "$N1X_WAKE_TIMER_MODULE did not load as set up; see: sudo dmesg | grep $N1X_WAKE_TIMER_MODULE"
            return 1
        fi
        ok "$N1X_WAKE_TIMER_MODULE loaded; wakes every $N1X_WAKE_TIMER_PERIOD s of sleep, log in /var/log/n1x-sleep.log"
    fi
}

n1x_wake_timer_uninstall() {
    local changed=0 rc f
    if n1x_wake_timer_loaded; then
        sudo modprobe -r "$N1X_WAKE_TIMER_MODULE" || { err "$N1X_WAKE_TIMER_MODULE would not unload"; return 1; }
        changed=1
    fi
    if [[ -n "$(dkms_versions "$N1X_WAKE_TIMER_PKG")" ]]; then
        dkms_remove_all "$N1X_WAKE_TIMER_PKG" || { err "$N1X_WAKE_TIMER_PKG could not be removed from DKMS"; return 1; }
        changed=1
    fi
    for f in "$(n1x_wake_timer_options)" "$(n1x_wake_timer_autoload)" "$(n1x_wake_timer_hook)"; do
        rc=0; remove_file "$f" || rc=$?
        case "$rc" in
            0) changed=1 ;;
            2) err "Could not remove $f"; return 1 ;;
        esac
    done

    if [[ "$changed" -eq 0 ]]; then
        ok "not installed"
        return 0
    fi
    ok "removed"
}
