# shellcheck shell=bash
# =============================================================================
# File        : .bash_aliases
# Author      : Nick Southorn
# Created     : 2019-07-30
# Version     : 2.0.0
# Updated     : 2026-12-30
#
# Description : Optional conveniences without replacing standard command semantics
# Language    : POSIX shell; used by Bash 4.2+ and Zsh 5+
# Platform    : Linux
# Dependencies: Commands are detected before optional aliases are installed
# Usage       : Source from an interactive shell
# Example     : . "$HOME/.bash_aliases"
#
# Changelog:
#   2.0.0 | 2026-12-30 | Keep cp/df/diff intact; respect Git upstream branches
# =============================================================================

if [ "${TERM:-dumb}" != dumb ] && [ -z "${NO_COLOR+x}" ]; then
    if command ls --color=auto -d . >/dev/null 2>&1; then
        alias ls='ls --color=auto'
    fi
    if printf '\n' | command grep --color=auto '' >/dev/null 2>&1; then
        alias grep='grep --color=auto'
    fi
fi
alias ll='ls -la'
alias la='ls -lA'
alias l='ls'
alias lk='ls -lSr'
alias lt='ls -ltr'
alias now='date +%T'
alias which='type -a'
alias h='history'
alias ..='cd ..'
alias src='. "$HOME/.bashrc"'
alias egrep='grep -E'
alias fgrep='grep -F'
alias nocomment="grep -Ev '^[[:space:]]*(#|$)'"
if command -v vim >/dev/null 2>&1; then alias vi='vim'; fi
if command -v bc >/dev/null 2>&1; then alias bc='bc -l'; fi
if command -v colordiff >/dev/null 2>&1; then alias cdiff='colordiff'; fi
if command -v pydf >/dev/null 2>&1; then alias cdf='pydf'; fi
if command -v rsync >/dev/null 2>&1; then alias cprogress='rsync -av --progress'; fi
if command -v lsblk >/dev/null 2>&1; then
    alias lsblkid='lsblk -o NAME,LABEL,FSTYPE,SIZE,UUID,MOUNTPOINT'
fi
if command -v git >/dev/null 2>&1; then
    alias g='git'
    alias gs='git status'
    alias ga='git add'
    alias gc='git commit -m'
    alias gp='git push'
    alias gl='git pull --ff-only'
    alias git-remove-recursive='git rm -r --'
fi
