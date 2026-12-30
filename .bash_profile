# shellcheck shell=bash
# =============================================================================
# File        : .bash_profile
# Author      : Nick Southorn
# Created     : 2019-07-30
# Version     : 2.0.0
# Updated     : 2026-12-30
#
# Description : Preserve native login setup and load portable Bash preferences
# Language    : Bash 4.2+
# Platform    : Linux
# Dependencies: Optional ~/.profile and installed dotfiles modules
# Usage       : Sourced by a Bash login shell
# Example     : bash --login
#
# Changelog:
#   2.0.0 | 2026-12-30 | Preserve .profile and avoid repeated PATH entries
# =============================================================================

if [ -r "$HOME/.profile" ]; then
    # shellcheck source=/dev/null
    . "$HOME/.profile"
fi
if [ -r "${XDG_CONFIG_HOME:-"$HOME/.config"}/dotfiles/env.sh" ]; then
    # shellcheck source=shell/env.sh
    . "${XDG_CONFIG_HOME:-"$HOME/.config"}/dotfiles/env.sh"
fi
case $- in
    *i*) [ ! -r "$HOME/.bashrc" ] || . "$HOME/.bashrc" ;;
esac
