#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-2.0-or-later
# Installs every piece of the overlay that this laptop needs. Each piece checks
# for its own hardware and skips itself otherwise. Safe to run again. Pieces
# that were retired (hid-asus, for the rc5 image) are removed wherever they
# are still installed.
#   ./install.sh              install
#   ./install.sh --check      list what applies and what would be removed, change nothing
#   ./install.sh --uninstall  remove every piece, back to Canonical's stack
set -euo pipefail

OVERLAY_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/common.sh
source "$OVERLAY_ROOT/lib/common.sh"
# shellcheck source=lib/dkms.sh
source "$OVERLAY_ROOT/lib/dkms.sh"
# shellcheck source=pieces/retired.sh
source "$OVERLAY_ROOT/pieces/retired.sh"
# shellcheck source=pieces/asus-atkd.sh
source "$OVERLAY_ROOT/pieces/asus-atkd.sh"
# shellcheck source=pieces/n1x-wake-timer.sh
source "$OVERLAY_ROOT/pieces/n1x-wake-timer.sh"

# In install order. Each name N has N_describe, N_applies, N_install and
# N_uninstall.
PIECES="asus_atkd n1x_wake_timer"

usage() {
    log "Usage: $0 [--check | --uninstall]"
    log "  (none)       install the pieces this laptop needs; remove retired ones"
    log "  --check      list what applies and what would be removed; change nothing"
    log "  --uninstall  remove every piece, back to Canonical's stack"
}

# uninstall: every piece, whatever the hardware, so a piece is removed even
# from a laptop it no longer matches.
uninstall() {
    local piece failed=""
    retired_remove || failed=" retired-hid-asus"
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

    if [[ "$check" -eq 1 ]]; then
        retired_check
    else
        retired_remove || failed=" retired-hid-asus"
    fi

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
