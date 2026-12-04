# shellcheck shell=bash
# SPDX-License-Identifier: GPL-2.0-or-later
# Checks on drivers/asus-atkd itself. Sourced by t-asus-atkd.sh.

ATKD_DRIVER="$ROOT/drivers/asus-atkd"

files_listed() {
    load pieces/asus-atkd.sh
    local f
    for f in "$ATKD_DRIVER"/*.c "$ATKD_DRIVER"/*.h Makefile dkms.conf; do
        has "installer copies $(basename "$f")" " $(basename "$f") " " $ASUS_ATKD_FILES "
    done
    for f in $ASUS_ATKD_FILES; do
        exists "$ATKD_DRIVER/$f"
    done
}
t "the installer copies every source file the driver has" files_listed

makefile_objects() {
    local make o
    make="$(cat "$ATKD_DRIVER/Makefile")"
    has "builds asus-atkd" "obj-m += asus-atkd.o" "$make"
    for o in $(sed -n 's/^asus-atkd-y := //p' "$ATKD_DRIVER/Makefile"); do
        exists "$ATKD_DRIVER/${o%.o}.c"
    done
    for o in "$ATKD_DRIVER"/*.c; do
        has "links $(basename "$o")" "$(basename "${o%.c}").o" "$make"
    done
}
t "the Makefile links every .c file and nothing else" makefile_objects

dkms_conf_names() {
    local conf
    conf="$(cat "$ATKD_DRIVER/dkms.conf")"
    has "package" 'PACKAGE_NAME="rtx-spark-asus-atkd"' "$conf"
    has "module" 'BUILT_MODULE_NAME[0]="asus-atkd"' "$conf"
}
t "dkms.conf builds asus-atkd as rtx-spark-asus-atkd" dkms_conf_names

udev_rule() {
    local rule
    rule="$(cat "$ATKD_DRIVER/61-rtx-spark-overlay-battery.rules")"
    has "system batteries" 'KERNEL=="BAT*"' "$rule"
    has "with an end threshold" 'ATTR{charge_control_end_threshold}!=""' "$rule"
    has "imports UPower's hwdb" "IMPORT{builtin}=\"hwdb 'battery:" "$rule"
    has "skips removals" 'ACTION=="remove", GOTO="rtx_spark_overlay_battery_end"' "$rule"
    has "label" 'LABEL="rtx_spark_overlay_battery_end"' "$rule"
}
t "the udev rule hands battery limits to UPower" udev_rule

# first_call FUNCTION TEXT: the first line of TEXT that calls FUNCTION,
# ignoring comments: /* ... */ and // on a line, and lines inside a block.
first_call() {
    sed -e 's|/\*.*\*/||g' -e 's|//.*||' <<<"$2" |
        grep -nE "(^|[^[:alnum:]_])$1\(" |
        grep -vE '^[0-9]+:[[:space:]]*(/\*|\*)' | head -1 | cut -d: -f1
}

fan_init_before_profile() {
    local probe init reg fan_init
    probe="$(sed -n '/^static int atkd_probe(/,/^}/p' "$ATKD_DRIVER/atkd_main.c")"
    [[ -n "$probe" ]] || { fail "atkd_main.c defines atkd_probe"; return; }
    init="$(first_call atkd_fan_init "$probe")"
    reg="$(first_call devm_platform_profile_register "$probe")"
    [[ -n "$init" ]] || { fail "probe calls atkd_fan_init"; return; }
    [[ -n "$reg" ]] || { fail "probe registers the platform profile"; return; }
    [[ "$init" -lt "$reg" ]] ||
        fail "probe registers the profile (line $reg of probe) before atkd_fan_init (line $init)"
    fan_init="$(sed -n '/^static void atkd_fan_init(/,/^}/p' "$ATKD_DRIVER/atkd_main.c")"
    [[ -n "$(first_call atkd_probe_fan "$fan_init")" ]] ||
        fail "atkd_fan_init decides through atkd_probe_fan from atkd_logic.h"
}
t "probe settles the fan mode before registering the platform profile" fan_init_before_profile

logic_unit_tests() {
    local cc="${CC:-cc}" out
    command -v "$cc" >/dev/null 2>&1 || { fail "no C compiler ($cc)"; return; }
    "$cc" -std=c11 -Wall -Wextra -Werror -I"$ATKD_DRIVER" \
        -o "$T/test_atkd_logic" "$ROOT/tests/c/test_atkd_logic.c" 2>"$T/cc.log"
    eq "compiles" "" "$(cat "$T/cc.log")"
    out="$("$T/test_atkd_logic" 2>&1)"
    eq "passes" 0 $?
    has "ran" "ok:" "$out"
    lacks "no failures" "FAIL" "$out"
}
t "atkd_logic.h passes its C tests" logic_unit_tests

# Only where the running kernel's headers are installed; elsewhere it says so.
module_builds() {
    local kdir
    kdir="/lib/modules/$(command uname -r)/build"
    if [[ ! -d "$kdir" ]]; then
        echo "  (skipped: no kernel headers at $kdir)"
        return
    fi
    cp -R "$ATKD_DRIVER" "$T/build"
    make -C "$kdir" M="$T/build" KCFLAGS=-Werror modules >"$T/make.log" 2>&1
    eq "builds without warnings" 0 $?
    exists "$T/build/asus-atkd.ko"
}
t "the module builds against the running kernel with warnings as errors" module_builds
