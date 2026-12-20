# shellcheck shell=bash
# SPDX-License-Identifier: GPL-2.0-or-later
# The laptop the n1x-wake-timer tests run against. Sourced after lib.sh and
# fakes.sh.

PKG="rtx-spark-n1x-wake-timer"
load lib/dkms.sh
load pieces/n1x-wake-timer.sh
VER="$(dkms_conf_version "$ROOT/drivers/n1x-wake-timer")"
[[ -n "$VER" ]] || {
    echo "no PACKAGE_VERSION in drivers/n1x-wake-timer/dkms.conf"
    rm -rf "$SUITE_TMP"
    exit 1
}
OPTIONS_TEXT="options n1x_wake_timer period=7200"
DRV() { echo "$T/overlay/drivers/n1x-wake-timer"; }

product() { printf '%s\n' "$1" >"$T/dmi/product_name"; }

laptop() {
    sandbox
    product "ProArt P16 H7607BA"
}

# As installed and loaded.
installed() {
    laptop
    # shellcheck disable=SC2086
    built "$PKG" "$VER" "$(DRV)" $N1X_WAKE_TIMER_FILES
    cp "$(DRV)/n1x-wake-timer-options.conf" "$(n1x_wake_timer_options)"
    cp "$(DRV)/n1x-wake-timer-load.conf" "$(n1x_wake_timer_autoload)"
    cp "$(DRV)/n1x-wake-timer.sleep" "$(n1x_wake_timer_hook)"
    chmod 755 "$(n1x_wake_timer_hook)"
    mkdir -p "$T/module/n1x_wake_timer/parameters"
    echo 7200 >"$T/module/n1x_wake_timer/parameters/period"
}

