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
# No ssh-agent, pass or network needed: each snippet guards its own tool.
out=$(env -i HOME="$home" PATH=/usr/bin:/bin TERM=dumb bash --norc --noprofile -ic 'source "$HOME/.bashrc"; echo LOADED-$?' 2>&1) || true
echo "$out" | tail -3
echo "$out" | grep -q "LOADED-0"
if echo "$out" | grep -qiE "command not found|syntax error|unbound variable"; then echo "errors while loading" >&2; exit 1; fi
# 35-ssh.sh starts an agent when none answers; stop exactly that one.
if [ -r "$home/.local/state/ssh/agent.env" ]; then
  pid=$(sed -n "s/^export SSH_AGENT_PID='\([0-9]*\)'$/\1/p" "$home/.local/state/ssh/agent.env")
  [ -z "$pid" ] || kill "$pid" 2>/dev/null || true
fi
echo OK
