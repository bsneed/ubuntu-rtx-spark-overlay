# shellcheck shell=bash
# SPDX-License-Identifier: GPL-2.0-or-later
# Stand-ins for what pieces/hid-asus.sh runs, for t-hid-asus.sh. Sourced.
#
# Knobs a test sets before calling the piece:
#   DKMS_STATUS  lines `dkms status` knows, e.g.
#                "rtx-spark-hid-asus/1.0, 7.0.0-test, aarch64: installed"
#   FAIL_ON      a pattern; any sudo command matching it fails
#   RUNNING      what `uname -r` says (default 7.0.0-test)

# hid_asus_sandbox: load the piece against a sandbox. OVERLAY_ROOT is a copy
# of the repository's drivers, so a test can edit them.
hid_asus_sandbox() {
    load lib/common.sh
    load pieces/hid-asus.sh
    mkdir -p "$T/overlay" "$T/sysfs" "$T/src" "$T/modprobe.d"
    cp -R "$ROOT/drivers" "$T/overlay/"
    OVERLAY_ROOT="$T/overlay"
    OVERLAY_SYSFS_HID="$T/sysfs"
    OVERLAY_USR_SRC="$T/src"
    OVERLAY_MODPROBE_D="$T/modprobe.d"
    DKMS_STATUS=""
    FAIL_ON="no-such-command"
    RUNNING="7.0.0-test"
    unset KREL
    mkdir -p "$T/sysfs/0018:0B05:4B42.0004"
}

uname() {
    [[ "${1:-}" == "-r" ]] && echo "$RUNNING"
}

# dkms status [PKG[/VER]] [-k KREL]: the DKMS_STATUS lines that match.
dkms() {
    local want="${2:-}" krel=""
    [[ "${3:-}" == "-k" ]] && krel="$4"
    if [[ "$1" != "status" ]]; then
        record "dkms $*"
        return 0
    fi
    printf '%s\n' "$DKMS_STATUS" | while IFS= read -r line; do
        [[ -n "$line" ]] || continue
        [[ "$line" == "$want"/* || "$line" == "$want,"* ]] || continue
        [[ -z "$krel" || "$line" == *", $krel, "* ]] || continue
        echo "$line"
    done
}

# sudo records the command and doesn't run it, except tee, which writes the
# file so a second run sees it.
sudo() {
    record "sudo $*"
    # shellcheck disable=SC2053  # FAIL_ON is a pattern
    [[ "$*" == $FAIL_ON ]] && return 1
    if [[ "$1" == "tee" ]]; then
        cat >"$2"
    fi
    return 0
}

systemctl() { record "systemctl $*"; }

# installed_as_built VERSION: DKMS has VERSION installed for the running
# kernel from the repository's own sources, and the options file is right.
installed_as_built() {
    local f
    DKMS_STATUS="rtx-spark-hid-asus/$1, $RUNNING, aarch64: installed"
    mkdir -p "$T/src/rtx-spark-hid-asus-$1"
    for f in $HID_ASUS_FILES; do
        cp "$T/overlay/drivers/hid-asus/$f" "$T/src/rtx-spark-hid-asus-$1/"
    done
    echo "$HID_ASUS_OPTIONS" >"$(hid_asus_conf)"
}

# before A B: command A was run before command B.
before() {
    local a b
    a="$(grep -n -F -- "$1" "$CALLS" | head -1 | cut -d: -f1)"
    b="$(grep -n -F -- "$2" "$CALLS" | head -1 | cut -d: -f1)"
    [[ -n "$a" && -n "$b" && "$a" -lt "$b" ]] || fail "'$1' should come before '$2'"
}
