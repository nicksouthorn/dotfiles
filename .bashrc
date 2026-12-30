# shellcheck shell=bash
# =============================================================================
# File        : .bashrc
# Author      : Nick Southorn
# Created     : 2019-07-30
# Version     : 2.0.0
# Updated     : 2026-12-30
#
# Description : Quiet, dependency-aware interactive Bash configuration
# Language    : Bash 4.2+
# Platform    : Linux
# Dependencies: Optional bash-completion and GNU dircolors
# Usage       : Sourced by interactive Bash; noninteractive loads return early
# Example     : bash
#
# Changelog:
#   2.0.0 | 2026-12-30 | Guard startup, deduplicate PATH and fix prompt wrapping
#   1.2   | 2019-07-30 | Previous workstation configuration
# =============================================================================

case $- in *i*) ;; *) return ;; esac

if [ -z "${_DOTFILES_SYSTEM_BASHRC-}" ] && [ -r /etc/bashrc ]; then
    _DOTFILES_SYSTEM_BASHRC=1
    # shellcheck source=/dev/null
    . /etc/bashrc
fi
if [ -r "${XDG_CONFIG_HOME:-"$HOME/.config"}/dotfiles/env.sh" ]; then
    # shellcheck source=shell/env.sh
    . "${XDG_CONFIG_HOME:-"$HOME/.config"}/dotfiles/env.sh"
fi

HISTCONTROL=ignoreboth
HISTSIZE=${HISTSIZE:-10000}
HISTFILESIZE=${HISTFILESIZE:-20000}
HISTTIMEFORMAT='%F %T '
shopt -s histappend histreedit histverify checkwinsize checkhash cmdhist
shopt -s cdspell extglob

if command -v dircolors >/dev/null 2>&1 && [ "${TERM:-dumb}" != dumb ] &&
    [ -z "${NO_COLOR+x}" ]; then
    if [ -r "$HOME/.dircolors" ]; then
        eval "$(dircolors -b "$HOME/.dircolors")"
    else
        eval "$(dircolors -b)"
    fi
fi
if [ -r "$HOME/.bash_aliases" ]; then
    . "$HOME/.bash_aliases"
fi
if [ -r "${XDG_CONFIG_HOME:-"$HOME/.config"}/dotfiles/functions.sh" ]; then
    # shellcheck source=shell/functions.sh
    . "${XDG_CONFIG_HOME:-"$HOME/.config"}/dotfiles/functions.sh"
fi

if ! declare -F _init_completion >/dev/null; then
    for _dotfiles_completion in /usr/share/bash-completion/bash_completion /etc/bash_completion; do
        if [ -r "$_dotfiles_completion" ]; then
            # shellcheck source=/dev/null
            . "$_dotfiles_completion"
            break
        fi
    done
    unset _dotfiles_completion
fi
if command -v git >/dev/null 2>&1 && ! complete -p git >/dev/null 2>&1 &&
    [ -r "${XDG_CONFIG_HOME:-"$HOME/.config"}/dotfiles/git-completion.bash" ]; then
    # shellcheck source=/dev/null
    . "${XDG_CONFIG_HOME:-"$HOME/.config"}/dotfiles/git-completion.bash"
fi

if [ "${TERM:-dumb}" = dumb ] || [ -n "${NO_COLOR+x}" ]; then
    PS1='[\u@\h \W]\$ '
else
    PS1='\[\e[1;34m\][\[\e[1;31m\]\u\[\e[1;34m\]@\h \w]\[\e[0m\]\$ '
fi
PS4='+ ${BASH_SOURCE}:${LINENO}: '
if [ -r "$HOME/.bashrc.local" ]; then
    # shellcheck source=/dev/null
    . "$HOME/.bashrc.local"
fi
