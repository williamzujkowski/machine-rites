#!/usr/bin/env bash
# shellcheck shell=bash
# Development tool hooks and aliases

# direnv
command -v direnv >/dev/null 2>&1 && eval "$(direnv hook bash)"

# zoxide
command -v zoxide >/dev/null 2>&1 && eval "$(zoxide init bash)"

# fzf key bindings and completion
command -v fzf >/dev/null 2>&1 && eval "$(fzf --bash 2>/dev/null)"

# bat aliases (Ubuntu packages it as batcat)
command -v batcat >/dev/null 2>&1 && {
    alias cat='batcat'
    alias less='batcat --paging=always'
}

# fd alias (Ubuntu packages it as fdfind)
command -v fdfind >/dev/null 2>&1 && alias fd='fdfind'

# Python aliases
alias py='python3'
alias venv='python3 -m venv'
alias activate='source venv/bin/activate 2>/dev/null || source .venv/bin/activate'

# Git aliases (additional)
alias gcm='git checkout main 2>/dev/null || git checkout master'
alias gfo='git fetch origin'

# Set default editors
export EDITOR="${EDITOR:-vim}"
export VISUAL="${VISUAL:-$EDITOR}"
