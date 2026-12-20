#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-2.0-or-later
# lib/dkms.sh: dkms_build builds for every installed kernel that has headers,
# so a laptop with two kernels keeps the module in both.
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
source "$(dirname "${BASH_SOURCE[0]}")/fakes.sh"

PKG="demo-pkg"

# A small package in the sandbox, as in t-dkms.sh.
demo() {
    sandbox
    mkdir -p "$T/demo"
    echo 'PACKAGE_VERSION="2.1"' >"$T/demo/dkms.conf"
    echo "int x;" >"$T/demo/a.c"
}

# headers K...: kernel K is installed with its headers.
headers() {
    local k
    for k in "$@"; do
        mkdir -p "$T/lib-modules/$k/build"
    done
}

other_kernel() {
    demo
    headers 7.0.0-test 7.0.0-other
    DKMS_STATUS="$PKG/2.1, 7.0.0-other, aarch64: installed"
    dkms_build "$PKG" 2.1 7.0.0-test "$T/demo" a.c
    eq "succeeds" 0 $?
    has "builds for KREL" "sudo dkms build $PKG/2.1 -k 7.0.0-test" "$(calls)"
    has "installs for KREL" "sudo dkms install $PKG/2.1 -k 7.0.0-test" "$(calls)"
    has "builds for the other kernel" "sudo dkms build $PKG/2.1 -k 7.0.0-other" "$(calls)"
    has "installs for the other kernel" "sudo dkms install $PKG/2.1 -k 7.0.0-other" "$(calls)"
    before "sudo dkms remove $PKG/2.1 --all" "sudo dkms install $PKG/2.1 -k 7.0.0-other"
    before "sudo dkms install $PKG/2.1 -k 7.0.0-test" "sudo dkms build $PKG/2.1 -k 7.0.0-other"
    before "sudo dkms build $PKG/2.1 -k 7.0.0-other" "sudo dkms install $PKG/2.1 -k 7.0.0-other"
}
t "dkms_build also builds and installs for another kernel with headers" other_kernel

no_headers() {
    demo
    headers 7.0.0-test 7.0.0-other
    mkdir -p "$T/lib-modules/6.9.0-bare/kernel"
    mkdir -p "$T/lib-modules/6.8.0-gone"
    ln -s "$T/no-such-headers" "$T/lib-modules/6.8.0-gone/build"
    dkms_build "$PKG" 2.1 7.0.0-test "$T/demo" a.c
    eq "succeeds" 0 $?
    has "builds for the kernel with headers" "sudo dkms build $PKG/2.1 -k 7.0.0-other" "$(calls)"
    lacks "skips a kernel without a build dir" "6.9.0-bare" "$(calls)"
    lacks "skips a build link to removed headers" "6.8.0-gone" "$(calls)"
}
t "dkms_build skips kernels without headers" no_headers

other_fails() {
    local step
    for step in "dkms build * -k 7.0.0-other" "dkms install * -k 7.0.0-other"; do
        demo
        : >"$CALLS"
        : >"$MSGS"
        headers 7.0.0-test 7.0.0-other 7.0.0-third
        FAIL_ON="$step"
        dkms_build "$PKG" 2.1 7.0.0-test "$T/demo" a.c
        eq "still succeeds when '$step' fails" 0 $?
        has "installed for KREL" "sudo dkms install $PKG/2.1 -k 7.0.0-test" "$(calls)"
        has "names the kernel" "warn: $PKG 2.1 did not build for 7.0.0-other" "$(msgs)"
        has "goes on to the next kernel" "sudo dkms install $PKG/2.1 -k 7.0.0-third" "$(calls)"
        lacks "no warning for the kernel that worked" "did not build for 7.0.0-third" "$(msgs)"
        has "says it worked" "ok: $PKG 2.1 built for 7.0.0-third too" "$(msgs)"
    done
}
t "a failure for another kernel only warns" other_fails

krel_fails() {
    local step
    for step in "dkms build * -k 7.0.0-test" "dkms install * -k 7.0.0-test"; do
        demo
        : >"$CALLS"
        headers 7.0.0-test 7.0.0-other
        FAIL_ON="$step"
        dkms_build "$PKG" 2.1 7.0.0-test "$T/demo" a.c
        eq "fails at '$step'" 1 $?
        lacks "nothing built for other kernels" "7.0.0-other" "$(calls)"
    done
}
t "a failure for KREL still fails and installs nothing more" krel_fails

krel_once() {
    demo
    headers 7.0.0-test 7.0.0-other
    dkms_build "$PKG" 2.1 7.0.0-test "$T/demo" a.c
    eq "succeeds" 0 $?
    eq "builds KREL once" 1 "$(count "sudo dkms build $PKG/2.1 -k 7.0.0-test")"
    eq "installs KREL once" 1 "$(count "sudo dkms install $PKG/2.1 -k 7.0.0-test")"
    eq "builds the other once" 1 "$(count "sudo dkms build $PKG/2.1 -k 7.0.0-other")"
}
t "dkms_build doesn't build KREL twice when it has headers too" krel_once

krel_without_headers() {
    demo
    headers 7.0.0-other
    dkms_build "$PKG" 2.1 7.0.0-next "$T/demo" a.c
    eq "succeeds" 0 $?
    has "builds for KREL anyway" "sudo dkms build $PKG/2.1 -k 7.0.0-next" "$(calls)"
    has "and the kernel with headers" "sudo dkms build $PKG/2.1 -k 7.0.0-other" "$(calls)"
}
t "KREL is built even when it isn't under the modules root" krel_without_headers

no_kernels() {
    demo
    dkms_build "$PKG" 2.1 7.0.0-test "$T/demo" a.c
    eq "succeeds" 0 $?
    eq "builds only KREL" 1 "$(count "sudo dkms build")"
    eq "installs only KREL" 1 "$(count "sudo dkms install")"
}
t "with no kernels under the modules root, only KREL is built" no_kernels

real_root() {
    demo
    unset OVERLAY_LIB_MODULES
    eq "defaults to /lib/modules" "/lib/modules" "$(dkms_modules_root)"
}
t "the modules root defaults to /lib/modules" real_root

finish
