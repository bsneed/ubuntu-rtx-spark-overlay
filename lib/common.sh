# shellcheck shell=bash
# SPDX-License-Identifier: GPL-2.0-or-later
# Shared by install.sh and the pieces. Sourced, not run.

log() { printf '%s\n' "$*"; }
ok() { printf '  ok: %s\n' "$*"; }
warn() { printf '  warning: %s\n' "$*" >&2; }
err() { printf '  error: %s\n' "$*" >&2; }

# refuse_root UID: fail when UID is 0.
#
# The installer works for the user who runs it (their GNOME session is told
# about new devices) and calls sudo itself for the steps that need root.
refuse_root() {
    if [[ "$1" -eq 0 ]]; then
        err "Don't run this as root or with sudo. Run it as yourself; it asks for sudo when a step needs it."
        return 1
    fi
}

# kernel_release: the kernel the pieces build for. KREL overrides it.
kernel_release() {
    echo "${KREL:-$(uname -r)}"
}

# install_file SRC DEST [MODE]: copy SRC to DEST (mode MODE, default 644)
# when they differ. With a MODE, a DEST with other permissions differs too.
# Returns 0 when DEST changed, 1 when it was already the same, 2 on failure.
install_file() {
    if cmp -s "$1" "$2"; then
        [[ -z "${3:-}" || -n "$(find "$2" -prune -perm "$3" 2>/dev/null)" ]] && return 1
    fi
    sudo install -m "${3:-644}" "$1" "$2" || return 2
}

# remove_file PATH: delete PATH if it exists. Returns 0 when it was removed,
# 1 when there was nothing to remove, 2 on failure.
remove_file() {
    [[ -e "$1" ]] || return 1
    sudo rm -f "$1" || return 2
}
