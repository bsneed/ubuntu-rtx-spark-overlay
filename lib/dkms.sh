# shellcheck shell=bash
# SPDX-License-Identifier: GPL-2.0-or-later
# DKMS helpers for the pieces that build a kernel module. Sourced; uses
# lib/common.sh. OVERLAY_USR_SRC stands in for /usr/src in the tests.

dkms_src_root() { echo "${OVERLAY_USR_SRC:-/usr/src}"; }

# dkms_conf_version DIR: PACKAGE_VERSION from DIR/dkms.conf.
dkms_conf_version() {
    sed -n 's/^PACKAGE_VERSION="\(.*\)"$/\1/p' "$1/dkms.conf"
}

# dkms_versions PKG: every version of PKG that DKMS knows, one a line.
dkms_versions() {
    command -v dkms >/dev/null 2>&1 || return 0
    dkms status "$1" 2>/dev/null | sed -n "s#^$1/\\([^,]*\\),.*#\\1#p" | sort -u
}

# dkms_current PKG VERSION KREL DIR FILE...: DKMS has VERSION installed for
# KREL, from sources identical to DIR's.
dkms_current() {
    local pkg="$1" ver="$2" krel="$3" dir="$4" src f
    shift 4
    src="$(dkms_src_root)/$pkg-$ver"
    dkms status "$pkg/$ver" -k "$krel" 2>/dev/null | grep -q ': installed' || return 1
    for f in "$@"; do
        cmp -s "$dir/$f" "$src/$f" || return 1
    done
}

# dkms_remove_all PKG: every version of PKG out of DKMS and the source tree.
dkms_remove_all() {
    local pkg="$1" old
    for old in $(dkms_versions "$pkg"); do
        sudo dkms remove "$pkg/$old" --all || return 1
        sudo rm -rf "$(dkms_src_root)/$pkg-$old" || return 1
    done
}

# dkms_build PKG VERSION KREL DIR FILE...: replace every installed version of
# PKG with DIR's VERSION and build it for KREL.
dkms_build() {
    local pkg="$1" ver="$2" krel="$3" dir="$4" src f
    shift 4
    src="$(dkms_src_root)/$pkg-$ver"
    if ! command -v dkms >/dev/null 2>&1; then
        sudo apt-get install -y dkms build-essential || return 1
    fi
    dkms_remove_all "$pkg" || return 1
    sudo rm -rf "$src" || return 1
    sudo install -d "$src" || return 1
    for f in "$@"; do
        sudo install -m 644 "$dir/$f" "$src/$f" || return 1
    done
    sudo dkms add "$pkg/$ver" || return 1
    sudo dkms build "$pkg/$ver" -k "$krel" || return 1
    sudo dkms install "$pkg/$ver" -k "$krel" || return 1
}
