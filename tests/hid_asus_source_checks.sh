# shellcheck shell=bash
# SPDX-License-Identifier: GPL-2.0-or-later
# Checks on drivers/hid-asus itself, so a vendored-file update can't quietly
# drop a fix. Sourced by t-hid-asus.sh.

HID_ASUS_DRIVER="$ROOT/drivers/hid-asus"

# The allow-list in asus_input_mapping: from the QUIRK_NO_CONSUMER_USAGES test
# to the first `return 0;` after it.
consumer_allow_list() {
    sed -n '/drvdata->quirks & QUIRK_NO_CONSUMER_USAGES &&/,/return 0;/p' "$HID_ASUS_DRIVER/hid-asus.c"
}

brightness_allowed() {
    local list
    list="$(consumer_allow_list)"
    has "brightness up" "case 0x6f:" "$list"
    has "brightness down" "case 0x70:" "$list"
    has "volume still there" "case 0xe9:" "$list"
}
t "the Consumer allow-list lets the brightness keys through" brightness_allowed

patch_matches_source() {
    local p
    for p in "$HID_ASUS_DRIVER"/patches/0007-*.patch; do
        cp "$HID_ASUS_DRIVER/hid-asus.c" "$T/hid-asus.c"
        patch --dry-run -R -s "$T/hid-asus.c" <"$p" >/dev/null 2>&1
        eq "$(basename "$p") is in hid-asus.c" 0 $?
    done
}
t "patch 0007 is exactly what hid-asus.c carries" patch_matches_source

readme_lists_patches() {
    local p n readme
    readme="$(cat "$HID_ASUS_DRIVER/README.md")"
    for p in "$HID_ASUS_DRIVER"/patches/*.patch; do
        n="$(basename "$p" | cut -c1-4)"
        has "README lists $n" "| \`$n\` |" "$readme"
    done
}
t "the driver README lists every patch" readme_lists_patches

dkms_conf_names() {
    local conf
    conf="$(cat "$HID_ASUS_DRIVER/dkms.conf")"
    has "package" 'PACKAGE_NAME="rtx-spark-hid-asus"' "$conf"
    has "module" 'BUILT_MODULE_NAME[0]="hid-asus"' "$conf"
    has "installs over the in-tree module" 'DEST_MODULE_LOCATION[0]="/updates/dkms"' "$conf"
}
t "dkms.conf builds hid-asus as rtx-spark-hid-asus" dkms_conf_names
