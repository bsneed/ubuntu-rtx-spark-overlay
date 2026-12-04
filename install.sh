#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-2.0-or-later
# Installs every piece of the overlay that this laptop needs. Each piece checks
# for its own hardware and skips itself otherwise. Safe to run again.
#   ./install.sh          install
#   ./install.sh --check  list the pieces that apply, change nothing
set -euo pipefail

OVERLAY_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/common.sh
source "$OVERLAY_ROOT/lib/common.sh"
# shellcheck source=pieces/hid-asus.sh
source "$OVERLAY_ROOT/pieces/hid-asus.sh"

# In install order. Each name N has N_describe, N_applies and N_install.
PIECES="hid_asus"

usage() {
    log "Usage: $0 [--check]"
}

main() {
    local check=0 piece failed=""
    case "${1:-}" in
        "") ;;
        --check) check=1 ;;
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
