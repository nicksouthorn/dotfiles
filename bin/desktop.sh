#!/usr/bin/env bash
# =============================================================================
# File        : desktop.sh
# Author      : Nick Southorn
# Created     : 2026-12-30
# Version     : 1.0.0
# Updated     : 2026-12-30
#
# Description : Launch available desktop tools without assuming LXDE or X11
# Language    : Bash 4.2+
# Platform    : Linux graphical sessions
# Dependencies: An available application for the selected action
# Usage       : dotfiles-desktop terminal|files|run|screenshot|displays
# Example     : dotfiles-desktop terminal
#
# Changelog:
#   1.0.0 | 2026-12-30 | Initial release
# =============================================================================

# Select only known executable names; never eval a configurable command string.
main() {
    [ "$#" -eq 1 ] || {
        printf 'Usage: dotfiles-desktop terminal|files|run|screenshot|displays\n' >&2
        return 2
    }
    [ -n "${DISPLAY-}${WAYLAND_DISPLAY-}" ] || {
        printf 'dotfiles: no graphical session is available\n' >&2
        return 1
    }
    local app
    case $1 in
        terminal)
            for app in x-terminal-emulator foot kitty alacritty xfce4-terminal xterm termite; do
                if command -v "$app" >/dev/null 2>&1; then
                    "$app"
                    return $?
                fi
            done
            ;;
        files)
            if command -v xdg-open >/dev/null 2>&1; then
                xdg-open "$HOME"
                return $?
            fi
            ;;
        run)
            if command -v rofi >/dev/null 2>&1; then
                rofi -show drun
                return $?
            elif command -v dmenu_run >/dev/null 2>&1; then
                dmenu_run
                return $?
            elif command -v lxpanelctl >/dev/null 2>&1; then
                lxpanelctl run
                return $?
            fi
            ;;
        screenshot)
            if command -v gnome-screenshot >/dev/null 2>&1; then
                gnome-screenshot -i
                return $?
            elif command -v spectacle >/dev/null 2>&1; then
                spectacle
                return $?
            elif command -v grim >/dev/null 2>&1; then
                grim "$HOME/screenshot-$(date -u +%Y%m%dT%H%M%S).png"
                return $?
            fi
            ;;
        displays)
            if [ "${XDG_SESSION_TYPE-}" = wayland ]; then
                printf 'dotfiles: configure displays through the Wayland compositor\n' >&2
                return 1
            fi
            if command -v lxrandr >/dev/null 2>&1; then
                lxrandr
                return $?
            elif command -v xrandr >/dev/null 2>&1; then
                xrandr --query
                return $?
            fi
            ;;
        *)
            printf 'dotfiles: unknown desktop action: %s\n' "$1" >&2
            return 2
            ;;
    esac
    printf 'dotfiles: no application installed for %s\n' "$1" >&2
    return 1
}
main "$@"
