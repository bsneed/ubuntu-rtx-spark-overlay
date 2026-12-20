# shellcheck shell=bash
# SPDX-License-Identifier: GPL-2.0-or-later
# Checks on drivers/n1x-wake-timer itself. Sourced by t-n1x-wake-timer-remove.sh.

WAKE_DRIVER="$ROOT/drivers/n1x-wake-timer"

# The files taken verbatim from amurgola/yoga-9-16n1x11-linux at e423b2db,
# hw/waketimer/. An update changes these on purpose, with the README.
UPSTREAM_C_SHA256="1dfc62b46bdb396ff12e4c570327c4f8d29fe38ea2bea0e408b5a6386830a2d9"
UPSTREAM_SLEEP_SHA256="4368a8ad5b868d4ada5b7ccfe45d30f63ae62296b26c3740496f88960692ea6b"

sha256() {
    if command -v sha256sum >/dev/null 2>&1; then
        sha256sum "$1" | cut -d' ' -f1
    else
        shasum -a 256 "$1" | cut -d' ' -f1
    fi
}

# vendored FILE SHA256: FILE is byte for byte the upstream file.
vendored() {
    [[ -f "$1" && "$(sha256 "$1")" == "$2" ]]
}

verbatim() {
    vendored "$WAKE_DRIVER/n1x_wake_timer.c" "$UPSTREAM_C_SHA256"
    eq "n1x_wake_timer.c is upstream's" 0 $?
    vendored "$WAKE_DRIVER/n1x-wake-timer.sleep" "$UPSTREAM_SLEEP_SHA256"
    eq "n1x-wake-timer.sleep is upstream's" 0 $?
    [[ -x "$WAKE_DRIVER/n1x-wake-timer.sleep" ]] || fail "n1x-wake-timer.sleep is executable"
}
t "the module and sleep hook are upstream's e423b2db files, unmodified" verbatim

verbatim_check_catches_edits() {
    cp "$WAKE_DRIVER/n1x_wake_timer.c" "$T/c"
    cp "$WAKE_DRIVER/n1x-wake-timer.sleep" "$T/sleep"
    vendored "$T/c" "$UPSTREAM_C_SHA256"
    eq "a copy passes" 0 $?
    printf ' ' >>"$T/c"
    vendored "$T/c" "$UPSTREAM_C_SHA256"
    eq "one added byte fails" 1 $?
    sed -i.bak 's/sleep/slep/' "$T/sleep"
    vendored "$T/sleep" "$UPSTREAM_SLEEP_SHA256"
    eq "an edited hook fails" 1 $?
    vendored "$T/missing" "$UPSTREAM_C_SHA256"
    eq "a missing file fails" 1 $?
}
t "the verbatim check fails on a modified or missing copy" verbatim_check_catches_edits

wake_files_listed() {
    local f
    for f in $N1X_WAKE_TIMER_FILES n1x-wake-timer.sleep n1x-wake-timer-options.conf n1x-wake-timer-load.conf; do
        exists "$WAKE_DRIVER/$f"
    done
    for f in "$WAKE_DRIVER"/*.c; do
        has "installer copies $(basename "$f")" " $(basename "$f") " " $N1X_WAKE_TIMER_FILES "
    done
}
t "the installer copies every source file the driver has" wake_files_listed

wake_dkms_conf() {
    local conf
    conf="$(cat "$WAKE_DRIVER/dkms.conf")"
    has "package" 'PACKAGE_NAME="rtx-spark-n1x-wake-timer"' "$conf"
    has "version" 'PACKAGE_VERSION="1.0"' "$conf"
    has "module" 'BUILT_MODULE_NAME[0]="n1x_wake_timer"' "$conf"
    has "Makefile builds it" "obj-m := n1x_wake_timer.o" "$(cat "$WAKE_DRIVER/Makefile")"
}
t "dkms.conf builds n1x_wake_timer as rtx-spark-n1x-wake-timer" wake_dkms_conf

# The piece's DMI names must be exactly the module's own.
dmi_names_match_module() {
    local src
    src="$(sed -n 's/.*dmi_match(DMI_PRODUCT_NAME, "\([^"]*\)").*/\1/p' "$WAKE_DRIVER/n1x_wake_timer.c" | sort)"
    eq "same names" "$src" "$(printf '%s\n' "$N1X_WAKE_TIMER_PRODUCTS" | sort)"
}
t "the piece gates on exactly the module's dmi_match names" dmi_names_match_module

wake_module_builds() {
    module_builds n1x-wake-timer n1x_wake_timer.ko
}
t "the module builds with warnings as errors against each kernel tree" wake_module_builds
