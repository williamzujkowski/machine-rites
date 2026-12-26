#!/usr/bin/env bash
# shellcheck shell=bash
# hstr (hh) configuration - enhances history search
# Note: history settings are in 00-hygiene.sh; this only adds hstr bindings

if command -v hstr >/dev/null 2>&1; then
    # Append ignorespace to existing HISTCONTROL (don't override erasedups)
    case "$HISTCONTROL" in
        *ignorespace*) ;;
        "") export HISTCONTROL="ignorespace" ;;
        *)  export HISTCONTROL="$HISTCONTROL:ignorespace" ;;
    esac

    # Sync history on prompt (append existing PROMPT_COMMAND)
    __hstr_prompt_cmd() {
        history -a
        history -n
    }
    case "$PROMPT_COMMAND" in
        *__hstr_prompt_cmd*) ;;
        "") PROMPT_COMMAND="__hstr_prompt_cmd" ;;
        *)  PROMPT_COMMAND="__hstr_prompt_cmd; $PROMPT_COMMAND" ;;
    esac

    # Bind Ctrl-r to hstr fuzzy search
    bind '"\C-r": "\C-a hstr -- \C-j"'

    # Arrow key substring search
    bind '"\e[A": history-search-backward'
    bind '"\e[B": history-search-forward'
fi
