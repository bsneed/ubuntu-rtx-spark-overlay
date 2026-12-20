# shellcheck shell=bash
# SPDX-License-Identifier: GPL-2.0-or-later
# DKMS helpers for the pieces that build a kernel module. Sourced; uses
# lib/common.sh. OVERLAY_USR_SRC and OVERLAY_LIB_MODULES stand in for
# /usr/src and /lib/modules in the tests.

dkms_src_root() { echo "${OVERLAY_USR_SRC:-/usr/src}"; }
dkms_modules_root() { echo "${OVERLAY_LIB_MODULES:-/lib/modules}"; }

# dkms_conf_version DIR: PACKAGE_VERSION from DIR/dkms.conf.
dkms_conf_version() {
    sed -n 's/^PACKAGE_VERSION="\(.*\)"$/\1/p' "$1/dkms.conf"
}

# dkms_versions PKG: every version of PKG that DKMS knows, one a line. A
# version it has only added shows as "PKG/VER: added", without a kernel. One
# whose sources are gone shows as "PKG/VER: broken" and is left out: dkms
# refuses to remove it (it needs `sudo rm -rf /var/lib/dkms/PKG/VER`).
dkms_versions() {
    command -v dkms >/dev/null 2>&1 || return 0
    dkms status "$1" 2>/dev/null |
        sed -n -e "/^$1\/[^,:]*: broken\$/d" -e "s#^$1/\\([^,:]*\\)[,:].*#\\1#p" | sort -u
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
# PKG with DIR's VERSION and build it for KREL. Then build it for every other
# kernel with headers, since replacing took it off those too; a kernel it
# doesn't build for only gets a warning.
dkms_build() {
    local pkg="$1" ver="$2" krel="$3" dir="$4" src f k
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
    for k in "$(dkms_modules_root)"/*/build; do
        [[ -d "$k" ]] || continue
        k="${k%/build}"
        k="${k##*/}"
        [[ "$k" == "$krel" ]] && continue
        if sudo dkms build "$pkg/$ver" -k "$k" && sudo dkms install "$pkg/$ver" -k "$k"; then
            ok "$pkg $ver built for $k too"
        else
            warn "$pkg $ver did not build for $k; that kernel goes without it"
        fi
    done
}
