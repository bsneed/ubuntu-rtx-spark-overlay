# shellcheck shell=bash
# SPDX-License-Identifier: GPL-2.0-or-later
# Builds a driver as a kernel module, warnings as errors. Sourced by the
# tests of the pieces that build one.
#
# Kernels: every directory in OVERLAY_TEST_KDIRS (colon-separated), the
# kernels the release targets; a directory listed there that doesn't exist is
# a failure, not a skip. Without OVERLAY_TEST_KDIRS, the running kernel's
# headers when they are installed.

# module_kdirs: the kernel trees to build against, one a line.
module_kdirs() {
    local running kdir
    if [[ -z "${OVERLAY_TEST_KDIRS:-}" ]]; then
        running="/lib/modules/$(command uname -r)/build"
        [[ -d "$running" ]] && echo "$running"
        return 0
    fi
    local IFS=:
    for kdir in $OVERLAY_TEST_KDIRS; do
        [[ -n "$kdir" ]] && echo "$kdir"
    done
    return 0
}

# module_builds DRIVER KO: build drivers/DRIVER from a copy in the test's temp
# dir against each kernel and check KO came out.
module_builds() {
    local driver="$1" ko="$2" kdir n=0 kdirs
    kdirs="$(module_kdirs)"
    if [[ -z "$kdirs" ]]; then
        echo "  (skipped: no kernel headers at /lib/modules/$(command uname -r)/build and no OVERLAY_TEST_KDIRS)"
        return
    fi
    while IFS= read -r kdir; do
        n=$((n + 1))
        if [[ ! -d "$kdir" ]]; then
            fail "no kernel tree at $kdir"
            continue
        fi
        cp -R "$ROOT/drivers/$driver" "$T/build-$n"
        if ! make -C "$kdir" M="$T/build-$n" KCFLAGS=-Werror modules >"$T/make-$n.log" 2>&1; then
            fail "$driver does not build against $kdir: $(grep -m1 -E 'error|Error' "$T/make-$n.log")"
            continue
        fi
        exists "$T/build-$n/$ko"
        echo "  built $driver against $kdir"
    done <<<"$kdirs"
}
