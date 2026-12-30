#!/usr/bin/env bash
# =============================================================================
# showServices.sh | v2.0.0 | Nick Southorn | 2026-12-30
# =============================================================================
# Purpose      : Compatibility entry point for the consolidated service report
# Requires     : Bash 4.2+, GNU readlink and bin/systemStatus.sh
# Usage        : bash showServices.sh
# Example      : showServices
#
# Changes:
#   v2.0.0 - 2026-12-30 - Replace incomplete script with shared implementation
# =============================================================================
DIR=$(dirname -- "$(readlink -f -- "${BASH_SOURCE[0]}")") || exit 1
if [ -f "$DIR/bin/systemStatus.sh" ]; then
    exec bash "$DIR/bin/systemStatus.sh" "$@"
else
    exec bash "$DIR/systemStatus" "$@"
fi
