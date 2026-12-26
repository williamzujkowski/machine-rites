#!/usr/bin/env bash
# shellcheck shell=bash
# mise owns language versions (node, Python) and puts their shims first.
# Python packages and command-line tools come from uv.
if [[ -x "$HOME/.local/bin/mise" ]]; then
  eval "$("$HOME/.local/bin/mise" activate bash)"
fi
