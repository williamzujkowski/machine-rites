#!/usr/bin/env bash
# Syntax, lint, and a real interactive shell in an empty home.
set -euo pipefail
cd "$(dirname "$0")/.."
files=(home/dot_bashrc home/dot_profile home/dot_bashrc.d/*.sh)
for f in "${files[@]}"; do bash -n "$f"; done
shellcheck -s bash --severity=warning "${files[@]}"
home=$(mktemp -d)
trap 'rm -rf "$home"' EXIT
mkdir -p "$home/.bashrc.d" "$home/.config"
cp home/dot_bashrc "$home/.bashrc"
cp home/dot_profile "$home/.profile"
cp home/dot_config/starship.toml "$home/.config/starship.toml"
for f in home/dot_bashrc.d/*.sh; do
  name=$(basename "$f"); name=${name#create_}; name=${name#private_}
  cp "$f" "$home/.bashrc.d/$name"
done
# A stand-in terraform that, like the real one, appends to ~/.bashrc when
# asked to install its completion: loading the shell must never ask.
mkdir -p "$home/stub-bin"
cat >"$home/stub-bin/terraform" <<'STUB'
#!/bin/sh
[ "$1" = "-install-autocomplete" ] && echo "complete -C /pinned/terraform terraform" >>"$HOME/.bashrc"
exit 0
STUB
chmod +x "$home/stub-bin/terraform"
# No ssh-agent, pass or network needed: each snippet guards its own tool.
out=$(env -i HOME="$home" PATH="$home/stub-bin:/usr/bin:/bin" TERM=dumb bash --norc --noprofile -ic 'source "$HOME/.bashrc"; echo LOADED-$?; complete -p terraform' 2>&1) || true
echo "$out" | tail -3
echo "$out" | grep -q "LOADED-0"
if echo "$out" | grep -qiE "command not found|syntax error|unbound variable"; then echo "errors while loading" >&2; exit 1; fi
if echo "$out" | grep -q "ADEPTUS MECHANICUS"; then echo "machine-spirit printed under TERM=dumb" >&2; exit 1; fi
if ! cmp -s home/dot_bashrc "$home/.bashrc"; then echo "loading the shell changed ~/.bashrc" >&2; exit 1; fi
echo "$out" | grep -qxF "complete -C 'terraform' terraform" || { echo "terraform completion is not resolved on PATH" >&2; exit 1; }
# Exercise the Machine Spirit greeting explicitly in a clean empty HOME.
ms_out=$(env -i HOME="$home" PATH="/usr/bin:/bin" TERM=xterm-256color NO_COLOR=1 COLUMNS=100 bash --norc --noprofile -ic 'source "$HOME/.bashrc"; machine-spirit --full; echo "---"; machine-spirit --compact; echo "---"; machine-spirit --litany' 2>&1)
if echo "$ms_out" | grep -qiE "command not found|syntax error|unbound variable"; then echo "errors in machine-spirit" >&2; exit 1; fi
echo "$ms_out" | grep -q "MACHINE-RITES" || { echo "machine-spirit missing MACHINE-RITES header" >&2; exit 1; }
echo "$ms_out" | grep -q "SPIRIT" || { echo "machine-spirit missing SPIRIT status" >&2; exit 1; }
# 35-ssh.sh starts an agent when none answers; stop exactly that one.
if [ -r "$home/.local/state/ssh/agent.env" ]; then
  pid=$(sed -n "s/^export SSH_AGENT_PID='\([0-9]*\)'$/\1/p" "$home/.local/state/ssh/agent.env")
  [ -z "$pid" ] || kill "$pid" 2>/dev/null || true
fi
echo OK
