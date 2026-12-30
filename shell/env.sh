# shellcheck shell=sh
# =============================================================================
# File        : env.sh
# Author      : Nick Southorn
# Created     : 2026-12-30
# Version     : 1.0.0
# Updated     : 2026-12-30
#
# Description : Shared, quiet login environment with idempotent PATH additions
# Language    : POSIX shell
# Platform    : Linux
# Dependencies: None required; an installed editor is selected if available
# Usage       : . "$HOME/.config/dotfiles/env.sh"
# Example     : . ./shell/env.sh
#
# Changelog:
#   1.0.0 | 2026-12-30 | Initial release
# =============================================================================

XDG_CONFIG_HOME=${XDG_CONFIG_HOME:-"$HOME/.config"}
XDG_CACHE_HOME=${XDG_CACHE_HOME:-"$HOME/.cache"}
XDG_DATA_HOME=${XDG_DATA_HOME:-"$HOME/.local/share"}
XDG_STATE_HOME=${XDG_STATE_HOME:-"$HOME/.local/state"}
export XDG_CONFIG_HOME XDG_CACHE_HOME XDG_DATA_HOME XDG_STATE_HOME

# Preserve caller PATH ordering while adding existing user directories once.
dotfiles_path_prepend() {
    [ -d "$1" ] || return 0
    case :${PATH-}: in
        *:"$1":*) ;;
        *) PATH=$1${PATH:+:$PATH} ;;
    esac
}
dotfiles_path_prepend "$HOME/bin"
dotfiles_path_prepend "$HOME/.local/bin"
export PATH
unset -f dotfiles_path_prepend

if [ -z "${EDITOR-}" ]; then
    if command -v vim >/dev/null 2>&1; then
        EDITOR=vim
    elif command -v vi >/dev/null 2>&1; then
        EDITOR='vi'
    fi
fi
if [ -n "${EDITOR-}" ]; then
    VISUAL=${VISUAL:-$EDITOR}
    export EDITOR VISUAL
fi
if [ -r "$XDG_CONFIG_HOME/dotfiles/env.local" ]; then
    # shellcheck source=/dev/null
    . "$XDG_CONFIG_HOME/dotfiles/env.local"
fi
