#!/usr/bin/env bash
# =============================================================================
# File        : systemStatus.sh
# Author      : Nick Southorn
# Created     : 2026-12-30
# Version     : 2.0.0
# Updated     : 2026-12-30
#
# Description : Show configured service states, including distro-name variants
# Language    : Bash 4.2+
# Platform    : Linux with running systemd
# Dependencies: systemctl, GNU coreutils and ../lib/monitor.sh
# Usage       : systemStatus
# Example     : systemStatus
#
# Changelog:
#   2.0.0 | 2026-12-30 | Consolidate service reports; distinguish missing services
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

# Resolve service aliases by LoadState; report query failures, not false states.
main() {
    [ "$#" -eq 0 ] || {
        printf 'Usage: systemStatus\n' >&2
        return 2
    }
    monitor_config || {
        printf 'dotfiles: invalid monitor configuration\n' >&2
        return 2
    }
    monitor_colors
    if ! command -v systemctl >/dev/null 2>&1 ||
        ! systemctl show-environment >/dev/null 2>&1; then
        printf 'dotfiles: service reporting requires a running systemd manager\n' >&2
        return 1
    fi
    local entry label names name info key value load active display color failed=0
    local -a candidates
    for entry in "${SERVICES[@]}"; do
        label=${entry%%|*}
        names=${entry#*|}
        IFS=',' read -r -a candidates <<<"$names"
        display=missing
        for name in "${candidates[@]}"; do
            info=$(systemctl show -p LoadState -p ActiveState -- "$name.service") ||
                {
                    display=query-failed
                    failed=1
                    break
                }
            load=''
            active=''
            while IFS='=' read -r key value; do
                case $key in LoadState) load=$value ;; ActiveState) active=$value ;; esac
            done <<<"$info"
            [ "$load" != not-found ] || continue
            if [ -z "$load" ] || [ -z "$active" ]; then
                display=query-failed
                failed=1
                break
            fi
            display=$active
            break
        done
        color=$RED
        [ "$display" != active ] || color=$GREEN
        printf '%-14s %s%s%s\n' "$label" "$color" "$display" "$RESET"
    done
    return "$failed"
}
main "$@"
