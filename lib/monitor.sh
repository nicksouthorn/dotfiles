# shellcheck shell=bash
# Shared settings and colours are consumed by the monitor entry points.
# shellcheck disable=SC2034
# =============================================================================
# File        : monitor.sh
# Author      : Nick Southorn
# Created     : 2026-12-30
# Version     : 1.0.0
# Updated     : 2026-12-30
#
# Description : Parse non-executable monitor settings and format terminal output
# Language    : Bash 4.2+
# Platform    : Linux
# Dependencies: Optional data at ~/.config/dotfiles/monitor.conf
# Usage       : Sourced by diskSpace.sh and systemStatus.sh
# Example     : . ./lib/monitor.sh
#
# Changelog:
#   1.0.0 | 2026-12-30 | Initial release
# =============================================================================

# Read only known keys; never execute configuration as shell commands.
monitor_config() {
    MAX_DISK_USAGE=80
    BAR_WIDTH=50
    MOUNTPOINTS=(/)
    SERVICES=('SSH|ssh,sshd' 'RSync|rsync,rsyncd' 'Docker|docker'
        'NTP|chronyd,chrony,ntpd,ntp' 'Firewall|firewalld,ufw'
        'PostgreSQL|postgresql' 'Redis|redis-server,redis')
    local file=${DOTFILES_MONITOR_CONFIG:-"${XDG_CONFIG_HOME:-"$HOME/.config"}/dotfiles/monitor.conf"}
    local key value mounts=0 services=0
    [ ! -e "$file" ] || [ -f "$file" ] || {
        printf 'dotfiles: monitor configuration is not a regular file\n' >&2
        return 1
    }
    [ -f "$file" ] || return 0
    while IFS='=' read -r key value || [ -n "$key" ]; do
        case $key in '' | \#*) continue ;; esac
        case $key in
            max_disk_usage)
                [[ $value =~ ^[0-9]{1,3}$ ]] && [ "$((10#$value))" -ge 1 ] &&
                    [ "$((10#$value))" -le 100 ] || return 2
                MAX_DISK_USAGE=$((10#$value))
                ;;
            bar_width)
                [[ $value =~ ^[0-9]{1,3}$ ]] && [ "$((10#$value))" -ge 10 ] &&
                    [ "$((10#$value))" -le 200 ] || return 2
                BAR_WIDTH=$((10#$value))
                ;;
            mountpoint)
                [[ $value = /* && $value != *$'\t'* ]] || return 2
                [ "$mounts" -ne 0 ] || MOUNTPOINTS=()
                mounts=1
                MOUNTPOINTS+=("$value")
                ;;
            service)
                [[ $value =~ ^[a-zA-Z0-9\ _-]+\|[a-zA-Z0-9@_.-]+(,[a-zA-Z0-9@_.-]+)*$ ]] || return 2
                [ "$services" -ne 0 ] || SERVICES=()
                services=1
                SERVICES+=("$value")
                ;;
            *)
                printf 'dotfiles: unknown monitor setting: %s\n' "$key" >&2
                return 2
                ;;
        esac
    done <"$file"
}

# Enable ANSI colours only on a real, colour-capable terminal when requested.
monitor_colors() {
    RED='' GREEN='' RESET=''
    if [ -t 1 ] && [ "${TERM:-dumb}" != dumb ] && [ -z "${NO_COLOR+x}" ]; then
        RED=$'\e[31m'
        GREEN=$'\e[32m'
        RESET=$'\e[0m'
    fi
}
