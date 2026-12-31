# =============================================================================
# File        : .zshrc
# Author      : Nick Southorn
# Created     : 2026-12-30
# Version     : 1.1.0
# Updated     : 2026-12-31
#
# Description : Zsh equivalents of the portable interactive Bash environment
# Language    : Zsh 5+
# Platform    : Linux
# Dependencies: Optional compinit and installed shared shell modules
# Usage       : Loaded by interactive Zsh
# Example     : zsh
#
# Changelog:
#   1.1.0 | 2026-12-31 | Add two-line context and exit-status prompt
#   1.0.0 | 2026-12-30 | Share environment, aliases and shell-neutral helpers
# =============================================================================

[[ -o interactive ]] || return
export VIRTUAL_ENV_DISABLE_PROMPT=1
[[ ! -r "${XDG_CONFIG_HOME:-"$HOME/.config"}/dotfiles/env.sh" ]] || source "${XDG_CONFIG_HOME:-"$HOME/.config"}/dotfiles/env.sh"
[[ ! -r "$HOME/.bash_aliases" ]] || source "$HOME/.bash_aliases"
[[ ! -r "${XDG_CONFIG_HOME:-"$HOME/.config"}/dotfiles/functions.sh" ]] || source "${XDG_CONFIG_HOME:-"$HOME/.config"}/dotfiles/functions.sh"
alias src='source "$HOME/.zshrc"'

HISTFILE=${HISTFILE:-"$HOME/.zsh_history"}
HISTSIZE=10000
SAVEHIST=10000
setopt APPEND_HISTORY HIST_IGNORE_ALL_DUPS HIST_IGNORE_SPACE COMPLETE_IN_WORD
unsetopt BEEP
autoload -Uz compinit
XDG_CACHE_HOME=${XDG_CACHE_HOME:-"$HOME/.cache"}
# -i excludes insecure completion directories rather than accepting them.
# Keep the dump in a private directory; skip completion if it cannot be prepared.
if [[ ! -L "$XDG_CACHE_HOME" && ! -L "$XDG_CACHE_HOME/dotfiles" ]]; then
    if (umask 077; mkdir -p "$XDG_CACHE_HOME/dotfiles") &&
        [[ -O "$XDG_CACHE_HOME/dotfiles" ]]; then
        if chmod 700 "$XDG_CACHE_HOME/dotfiles"; then
            compinit -i -d "$XDG_CACHE_HOME/dotfiles/zcompdump"
        else
            print -u2 'dotfiles: cannot protect completion cache'
        fi
    else
        print -u2 'dotfiles: cannot initialise private completion cache'
    fi
else
    print -u2 'dotfiles: refusing symlinked completion cache'
fi
# Capture status before other precmd hooks and protect literal percent signs.
_dotfiles_zsh_prompt() {
    local exit_code=$?
    if (( $+functions[dotfiles_prompt_info] )); then
        _DOTFILES_ZSH_INFO=$(dotfiles_prompt_info "$exit_code")
        _DOTFILES_ZSH_INFO=${_DOTFILES_ZSH_INFO//\%/%%}
    else
        _DOTFILES_ZSH_INFO='%n@%m %~'
    fi
    return "$exit_code"
}
precmd_functions=(_dotfiles_zsh_prompt ${precmd_functions:#_dotfiles_zsh_prompt})
setopt PROMPT_SUBST
if [[ ${TERM:-dumb} = dumb || -n ${NO_COLOR+x} ]]; then
    PROMPT=$'%D{%H:%M:%S} ${_DOTFILES_ZSH_INFO}\n> '
else
    PROMPT=$'%F{blue}%D{%H:%M:%S} ${_DOTFILES_ZSH_INFO}%f\n> '
fi
[[ ! -r "$HOME/.zshrc.local" ]] || source "$HOME/.zshrc.local"
