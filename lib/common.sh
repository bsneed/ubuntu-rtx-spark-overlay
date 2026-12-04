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
