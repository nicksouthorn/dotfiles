#!/usr/bin/env bash
# =============================================================================
# File        : diskSpace.sh
# Author      : Nick Southorn
# Created     : 2026-12-30
# Version     : 2.0.0
# Updated     : 2026-12-30
#
# Description : Report allocated filesystem usage with optional terminal bars
# Language    : Bash 4.2+
# Platform    : Linux
# Dependencies: GNU df/coreutils and ../lib/monitor.sh
# Usage       : diskSpace [MOUNTPOINT ...]
# Example     : diskSpace / /home
#
# Changelog:
#   2.0.0 | 2026-12-30 | Validate settings, handle paths and support plain output
# =============================================================================
set -uo pipefail
DIR=$(dirname -- "$(readlink -f -- "${BASH_SOURCE[0]}")") || exit 1
if [ -r "${XDG_CONFIG_HOME:-"$HOME/.config"}/dotfiles/monitor.sh" ]; then
    # shellcheck source=lib/monitor.sh
    . "${XDG_CONFIG_HOME:-"$HOME/.config"}/dotfiles/monitor.sh"
else
    # shellcheck source=lib/monitor.sh
    . "$DIR/../lib/monitor.sh"
fi

# Query df once per mountpoint and bound bar rendering to 0..100 percent.
main() {
    monitor_config || {
        printf 'dotfiles: invalid monitor configuration\n' >&2
        return 2
    }
    monitor_colors
    [ "$#" -eq 0 ] || MOUNTPOINTS=("$@")
    local point output percent filled bar rest color failed=0
    for point in "${MOUNTPOINTS[@]}"; do
        output=$(command df -Pk -- "$point") || {
            failed=1
            continue
        }
        percent=$(awk 'NR == 2 { sub(/%$/, "", $5); print $5 }' <<<"$output")
        [[ $percent =~ ^[0-9]+$ ]] || {
            printf 'dotfiles: cannot parse df output for %s\n' "$point" >&2
            failed=1
            continue
        }
        color=$GREEN
        [ "$percent" -lt "$MAX_DISK_USAGE" ] || color=$RED
        printf '%s: %s%s%%%s used\n' "$point" "$color" "$percent" "$RESET"
        if [ -t 1 ] && [ "${TERM:-dumb}" != dumb ]; then
            filled=$((percent * BAR_WIDTH / 100))
            [ "$filled" -le "$BAR_WIDTH" ] || filled=$BAR_WIDTH
            printf -v bar '%*s' "$filled" ''
            printf -v rest '%*s' "$((BAR_WIDTH - filled))" ''
            printf '%s[%s%s]%s\n' "$color" "${bar// /=}" "${rest// /-}" "$RESET"
        fi
    done
    return "$failed"
}
main "$@"
