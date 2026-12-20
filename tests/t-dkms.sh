#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-2.0-or-later
# lib/dkms.sh and the file helpers in lib/common.sh.
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
source "$(dirname "${BASH_SOURCE[0]}")/fakes.sh"

PKG="demo-pkg"

# A small package in the sandbox: two files and a dkms.conf.
demo() {
    sandbox
    mkdir -p "$T/demo"
    echo 'PACKAGE_VERSION="2.1"' >"$T/demo/dkms.conf"
    echo "int x;" >"$T/demo/a.c"
}

conf_version() {
    demo
    eq "reads it" "2.1" "$(dkms_conf_version "$T/demo")"
    echo 'PACKAGE_NAME="x"' >"$T/demo/dkms.conf"
    eq "none" "" "$(dkms_conf_version "$T/demo")"
}
t "dkms_conf_version reads PACKAGE_VERSION" conf_version

versions_listed() {
    demo
    DKMS_STATUS="$PKG/1.0, 7.0.0-test, aarch64: installed
$PKG/1.0, 6.9.0-old, aarch64: installed
$PKG/0.9, 6.9.0-old, aarch64: built
demo-pkg-other/5.0, 7.0.0-test, aarch64: installed"
    eq "each version once, other packages left out" "0.9
1.0" "$(dkms_versions "$PKG")"
    DKMS_STATUS=""
    eq "nothing installed" "" "$(dkms_versions "$PKG")"
}
t "dkms_versions lists each version of one package" versions_listed

versions_without_kernel() {
    demo
    DKMS_STATUS="$PKG/1.0: added"
    eq "added only" "1.0" "$(dkms_versions "$PKG")"
    # dkms 3.2 refuses to remove a broken version, so it isn't listed.
    DKMS_STATUS="$PKG/0.9: broken"
    eq "broken left out" "" "$(dkms_versions "$PKG")"
    DKMS_STATUS="$PKG/2.1: added
$PKG/1.0, 7.0.0-test, aarch64: installed
$PKG/0.9: broken
demo-pkg-other/5.0: added"
    eq "mixed with installed lines" "1.0
2.1" "$(dkms_versions "$PKG")"
    : >"$CALLS"
    dkms_remove_all "$PKG"
    eq "removes the rest" 0 $?
    lacks "never asks dkms to remove a broken one" "$PKG/0.9" "$(calls)"
}
t "dkms_versions counts versions DKMS has only added, not broken ones" versions_without_kernel

current_when_identical() {
    demo
    built "$PKG" 2.1 "$T/demo" a.c dkms.conf
    dkms_current "$PKG" 2.1 7.0.0-test "$T/demo" a.c dkms.conf
    eq "current" 0 $?
}
t "dkms_current: installed for the kernel from identical sources" current_when_identical

not_current() {
    demo
    built "$PKG" 2.1 "$T/demo" a.c dkms.conf
    dkms_current "$PKG" 2.1 6.9.0-other "$T/demo" a.c dkms.conf
    eq "another kernel" 1 $?
    dkms_current "$PKG" 2.2 7.0.0-test "$T/demo" a.c dkms.conf
    eq "another version" 1 $?
    echo "int y;" >>"$T/demo/a.c"
    dkms_current "$PKG" 2.1 7.0.0-test "$T/demo" a.c dkms.conf
    eq "a changed file" 1 $?
    rm "$T/src/$PKG-2.1/dkms.conf"
    dkms_current "$PKG" 2.1 7.0.0-test "$T/demo" dkms.conf
    eq "a missing file" 1 $?
    DKMS_STATUS="$PKG/2.1, 7.0.0-test, aarch64: built"
    dkms_current "$PKG" 2.1 7.0.0-test "$T/demo"
    eq "built but not installed" 1 $?
    DKMS_STATUS="$PKG/2.1: added"
    dkms_current "$PKG" 2.1 7.0.0-test "$T/demo"
    eq "added but not built" 1 $?
}
t "dkms_current: anything but an identical install is not current" not_current

build_fresh() {
    demo
    dkms_build "$PKG" 2.1 7.0.0-test "$T/demo" a.c dkms.conf
    eq "succeeds" 0 $?
    exists "$T/src/$PKG-2.1/a.c"
    exists "$T/src/$PKG-2.1/dkms.conf"
    has "adds" "sudo dkms add $PKG/2.1" "$(calls)"
    has "builds" "sudo dkms build $PKG/2.1 -k 7.0.0-test" "$(calls)"
    has "installs" "sudo dkms install $PKG/2.1 -k 7.0.0-test" "$(calls)"
    before "sudo dkms add" "sudo dkms build"
    before "sudo dkms build" "sudo dkms install"
    lacks "no apt with dkms present" "apt-get" "$(calls)"
}
t "dkms_build copies the sources and adds, builds, installs" build_fresh

build_replaces_old() {
    demo
    mkdir -p "$T/src/$PKG-1.0" "$T/src/$PKG-2.1"
    echo stale >"$T/src/$PKG-2.1/stale.c"
    DKMS_STATUS="$PKG/1.0, 7.0.0-test, aarch64: installed
$PKG/1.0, 6.9.0-old, aarch64: installed"
    dkms_build "$PKG" 2.1 7.0.0-test "$T/demo" a.c
    eq "succeeds" 0 $?
    eq "removes 1.0 once" 1 "$(count "sudo dkms remove $PKG/1.0 --all")"
    absent "$T/src/$PKG-1.0"
    absent "$T/src/$PKG-2.1/stale.c"
    before "sudo dkms remove" "sudo dkms add"
}
t "dkms_build removes older versions and stale sources first" build_replaces_old

build_stops() {
    local step
    for step in "dkms remove*" "install -m 644*" "dkms add*" "dkms build*"; do
        demo
        : >"$CALLS"
        DKMS_STATUS="$PKG/1.0, 7.0.0-test, aarch64: installed"
        FAIL_ON="$step"
        dkms_build "$PKG" 2.1 7.0.0-test "$T/demo" a.c
        eq "fails at $step" 1 $?
        lacks "nothing installed after $step" "sudo dkms install" "$(calls)"
    done
}
t "dkms_build stops at the first failing step" build_stops

no_dkms() {
    demo
    unset -f dkms
    local tool
    mkdir -p "$T/bin"
    for tool in sed sort tr grep cmp cat head cut cp mkdir install rm; do
        ln -s "$(command -v "$tool")" "$T/bin/$tool"
    done
    PATH="$T/bin"
    eq "no versions without dkms" "" "$(dkms_versions "$PKG")"
    dkms_build "$PKG" 2.1 7.0.0-test "$T/demo" a.c
    eq "succeeds" 0 $?
    has "installs dkms first" "sudo apt-get install -y dkms build-essential" "$(calls)"
    before "apt-get install" "sudo dkms add"
}
t "dkms is installed when it's missing" no_dkms

remove_all() {
    demo
    mkdir -p "$T/src/$PKG-1.0" "$T/src/$PKG-2.1"
    DKMS_STATUS="$PKG/1.0, 7.0.0-test, aarch64: installed
$PKG/2.1, 7.0.0-test, aarch64: installed"
    dkms_remove_all "$PKG"
    eq "succeeds" 0 $?
    has "removes 1.0" "sudo dkms remove $PKG/1.0 --all" "$(calls)"
    has "removes 2.1" "sudo dkms remove $PKG/2.1 --all" "$(calls)"
    absent "$T/src/$PKG-1.0"
    absent "$T/src/$PKG-2.1"
    : >"$CALLS"
    DKMS_STATUS=""
    dkms_remove_all "$PKG"
    eq "nothing to remove" 0 $?
    eq "runs nothing" "" "$(calls)"
}
t "dkms_remove_all removes every version and its sources" remove_all

install_file_cases() {
    demo
    local rc
    echo one >"$T/new"
    rc=0; install_file "$T/new" "$T/modprobe.d/x.conf" || rc=$?
    eq "a new file changes" 0 "$rc"
    eq "copied" "one" "$(cat "$T/modprobe.d/x.conf")"
    : >"$CALLS"
    rc=0; install_file "$T/new" "$T/modprobe.d/x.conf" || rc=$?
    eq "the same file doesn't" 1 "$rc"
    eq "and runs nothing" "" "$(calls)"
    echo two >"$T/new"
    FAIL_ON="install *"
    rc=0; install_file "$T/new" "$T/modprobe.d/x.conf" || rc=$?
    eq "a failed copy" 2 "$rc"
}
t "install_file copies only on a difference and reports which" install_file_cases

install_file_mode() {
    demo
    local rc dest="$T/modprobe.d/hook"
    echo one >"$T/new"
    rc=0; install_file "$T/new" "$dest" 755 || rc=$?
    eq "a new file changes" 0 "$rc"
    has "with the mode" "sudo install -m 755 $T/new $dest" "$(calls)"
    exists "$(find "$dest" -prune -perm 755)"
    : >"$CALLS"
    rc=0; install_file "$T/new" "$dest" 755 || rc=$?
    eq "same content and mode don't" 1 "$rc"
    eq "and run nothing" "" "$(calls)"
    chmod 644 "$dest"
    rc=0; install_file "$T/new" "$dest" 755 || rc=$?
    eq "same content, other mode changes" 0 "$rc"
    exists "$(find "$dest" -prune -perm 755)"
    chmod 600 "$dest"
    : >"$CALLS"
    rc=0; install_file "$T/new" "$dest" || rc=$?
    eq "without a mode, permissions don't count" 1 "$rc"
    eq "so nothing runs" "" "$(calls)"
}
t "install_file with a mode also puts the mode right" install_file_mode

remove_file_cases() {
    demo
    local rc
    echo x >"$T/modprobe.d/x.conf"
    rc=0; remove_file "$T/modprobe.d/x.conf" || rc=$?
    eq "removed" 0 "$rc"
    absent "$T/modprobe.d/x.conf"
    rc=0; remove_file "$T/modprobe.d/x.conf" || rc=$?
    eq "nothing there" 1 "$rc"
    echo x >"$T/modprobe.d/x.conf"
    FAIL_ON="rm *"
    rc=0; remove_file "$T/modprobe.d/x.conf" || rc=$?
    eq "a failed removal" 2 "$rc"
}
t "remove_file removes only what exists and reports which" remove_file_cases

finish
