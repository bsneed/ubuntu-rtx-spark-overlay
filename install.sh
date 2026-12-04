#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-2.0-or-later
# Installs every piece of the overlay that this laptop needs. Each piece checks
# for its own hardware and skips itself otherwise. Safe to run again.
#   ./install.sh              install
#   ./install.sh --check      list the pieces that apply, change nothing
#   ./install.sh --uninstall  remove every piece, back to Canonical's stack
set -euo pipefail

OVERLAY_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/common.sh
source "$OVERLAY_ROOT/lib/common.sh"
# shellcheck source=lib/dkms.sh
source "$OVERLAY_ROOT/lib/dkms.sh"
# shellcheck source=pieces/hid-asus.sh
source "$OVERLAY_ROOT/pieces/hid-asus.sh"
# shellcheck source=pieces/asus-atkd.sh
source "$OVERLAY_ROOT/pieces/asus-atkd.sh"

# In install order. Each name N has N_describe, N_applies, N_install and
# N_uninstall.
PIECES="hid_asus asus_atkd"

usage() {
    log "Usage: $0 [--check | --uninstall]"
}

# uninstall: every piece, whatever the hardware, so a piece is removed even
# from a laptop it no longer matches.
uninstall() {
    local piece failed=""
    for piece in $PIECES; do
        log "== remove $("${piece}_describe")"
        "${piece}_uninstall" || failed="$failed $piece"
    done
    if [[ -n "$failed" ]]; then
        err "Failed:$failed"
        return 1
    fi
}

main() {
    local check=0 piece failed=""
    case "${1:-}" in
        "") ;;
        --check) check=1 ;;
        --uninstall) uninstall; return ;;
        -h | --help) usage; return 0 ;;
        *) usage; return 2 ;;
    esac

    for piece in $PIECES; do
        if ! "${piece}_applies"; then
            log "skip $("${piece}_describe"): not this hardware"
            continue
        fi
        if [[ "$check" -eq 1 ]]; then
            log "applies $("${piece}_describe")"
            continue
        fi
        log "== $("${piece}_describe")"
        "${piece}_install" || failed="$failed $piece"
    done

    if [[ -n "$failed" ]]; then
        err "Failed:$failed"
        return 1
    fi
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    refuse_root "$(id -u)" || exit 1
    main "$@"
fi
