# shellcheck shell=bash
# SPDX-License-Identifier: GPL-2.0-or-later
# Stand-ins for what the pieces run, shared by their tests. Sourced after
# lib.sh.
#
# Knobs a test sets before calling a piece:
#   DKMS_STATUS  lines `dkms status` knows, e.g.
#                "rtx-spark-asus-atkd/1.0.1, 7.0.0-test, aarch64: installed"
#   FAIL_ON      a pattern; any sudo command matching it fails
#   RUNNING      what `uname -r` says (default 7.0.0-test)
#   REGISTERS    0 makes `modprobe asus_atkd` load without registering
#   PERIOD       what n1x_wake_timer's period reads once loaded (default 7200)

# sandbox: load the libraries and every piece against a sandbox. OVERLAY_ROOT
# is a copy of the repository's drivers, so a test can edit them.
sandbox() {
    load lib/common.sh
    load lib/dkms.sh
    load pieces/retired.sh
    load pieces/asus-atkd.sh
    load pieces/n1x-wake-timer.sh
    mkdir -p "$T/overlay" "$T/src" "$T/lib-modules" "$T/modprobe.d" "$T/rules.d" "$T/modules-load.d" \
        "$T/system-sleep" "$T/dmi" "$T/acpi" "$T/profiles" "$T/module"
    cp -R "$ROOT/drivers" "$T/overlay/"
    OVERLAY_ROOT="$T/overlay"
    OVERLAY_USR_SRC="$T/src"
    OVERLAY_LIB_MODULES="$T/lib-modules"
    OVERLAY_MODPROBE_D="$T/modprobe.d"
    OVERLAY_UDEV_RULES_D="$T/rules.d"
    OVERLAY_MODULES_LOAD_D="$T/modules-load.d"
    OVERLAY_SYSTEM_SLEEP="$T/system-sleep"
    OVERLAY_SYSFS_DMI="$T/dmi"
    OVERLAY_SYSFS_ACPI="$T/acpi"
    OVERLAY_SYSFS_PROFILES="$T/profiles"
    OVERLAY_SYSFS_MODULE="$T/module"
    DKMS_STATUS=""
    FAIL_ON="no-such-command"
    RUNNING="7.0.0-test"
    REGISTERS=1
    PERIOD=7200
    unset KREL
}

uname() {
    [[ "${1:-}" == "-r" ]] && echo "$RUNNING"
}

# dkms status [PKG[/VER]] [-k KREL]: the DKMS_STATUS lines that match. As
# in dkms, a line with no kernel ("PKG/VER: added") shows for any KREL.
dkms() {
    local want="${2:-}" krel="" line
    [[ "${3:-}" == "-k" ]] && krel="$4"
    if [[ "$1" != "status" ]]; then
        record "dkms $*"
        return 0
    fi
    printf '%s\n' "$DKMS_STATUS" | while IFS= read -r line; do
        [[ -n "$line" ]] || continue
        [[ "$line" == "$want"/* || "$line" == "$want,"* || "$line" == "$want:"* ]] || continue
        [[ -z "$krel" || "$line" == *", $krel, "* || "$line" != *,* ]] || continue
        echo "$line"
    done
}

# A profile handler registered under NAME, as the kernel lists them.
profile() {
    mkdir -p "$T/profiles/platform-profile-$2"
    echo "$1" >"$T/profiles/platform-profile-$2/name"
}

# forget PKG/VER: DKMS no longer knows that version, on any kernel.
forget() {
    local line keep=""
    while IFS= read -r line; do
        [[ -z "$line" || "$line" == "$1,"* || "$line" == "$1:"* ]] && continue
        keep="${keep:+$keep
}$line"
    done <<<"$DKMS_STATUS"
    DKMS_STATUS="$keep"
}

# sudo records the command. `dkms remove PKG/VER --all` forgets PKG/VER.
# install, rm and tee run for real, but only on paths inside the sandbox;
# modprobe of asus_atkd and n1x_wake_timer acts out the module coming and
# going; everything else only records.
sudo() {
    local a
    record "sudo $*"
    # shellcheck disable=SC2053  # FAIL_ON is a pattern
    [[ "$*" == $FAIL_ON ]] && return 1
    case "$1 ${2:-} ${3:-}" in
        "dkms remove "*)
            [[ "${4:-}" == "--all" ]] && forget "$3"
            return 0 ;;
        "modprobe asus_atkd "*)
            mkdir -p "$T/module/asus_atkd"
            [[ "$REGISTERS" -eq 1 ]] && profile asus-atkd 9
            return 0 ;;
        "modprobe -r asus_atkd")
            rm -rf "$T/module/asus_atkd" "$T/profiles/platform-profile-9"
            return 0 ;;
        "modprobe n1x_wake_timer "*)
            mkdir -p "$T/module/n1x_wake_timer/parameters"
            echo "$PERIOD" >"$T/module/n1x_wake_timer/parameters/period"
            return 0 ;;
        "modprobe -r n1x_wake_timer")
            rm -rf "$T/module/n1x_wake_timer"
            return 0 ;;
    esac
    case "$1" in
        install | rm | tee) ;;
        *) return 0 ;;
    esac
    for a in "$@"; do
        if [[ "$a" == /* && "$a" != "$T"/* ]]; then
            fail "sudo $1 outside the sandbox: $a"
            return 1
        fi
    done
    command "$@"
}

systemctl() { record "systemctl $*"; }

# built PKG VERSION DIR FILE...: DKMS has VERSION of PKG installed for the
# running kernel, from DIR's own sources.
built() {
    local pkg="$1" ver="$2" dir="$3" f
    shift 3
    DKMS_STATUS="${DKMS_STATUS:+$DKMS_STATUS
}$pkg/$ver, $RUNNING, aarch64: installed"
    mkdir -p "$T/src/$pkg-$ver"
    for f in "$@"; do
        cp "$dir/$f" "$T/src/$pkg-$ver/"
    done
}

# before A B: command A was run before command B.
before() {
    local a b
    a="$(grep -n -F -- "$1" "$CALLS" | head -1 | cut -d: -f1)"
    b="$(grep -n -F -- "$2" "$CALLS" | head -1 | cut -d: -f1)"
    [[ -n "$a" && -n "$b" && "$a" -lt "$b" ]] || fail "'$1' should come before '$2'"
}

# count NEEDLE: how many recorded commands contain NEEDLE.
count() {
    grep -c -F -- "$1" "$CALLS" || true
}
