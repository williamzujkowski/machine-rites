# machine-rites

Personal shell dotfiles, applied with [chezmoi](https://www.chezmoi.io/).

This repository used to carry its own bootstrap scripts, tool installers and
test harness. Machine setup now lives in configuration management; what is
left here is only what belongs in a home directory. The earlier tree is in
the Git history (tag `v2-bootstrap`).

## What it manages

| Target | Purpose |
|---|---|
| `~/.bashrc` | Sources every `~/.bashrc.d/*.sh` in order; nothing else |
| `~/.profile` | Login PATH (`~/bin`, `~/.local/bin`) |
| `~/.bashrc.d/00-hygiene.sh` | History, shell options, XDG directories, PATH |
| `~/.bashrc.d/10-bash-completion.sh` | System bash completion |
| `~/.bashrc.d/20-mise.sh` | Activates mise (node, Python versions) |
| `~/.bashrc.d/30-secrets.sh` | Exports `pass` entries under `$PASS_PREFIX` (default `personal`) |
| `~/.bashrc.d/35-ssh.sh` | Reuses one ssh-agent; keeps the desktop session's agent when there is one |
| `~/.bashrc.d/40-tools.sh` | uv completion, Cargo, Deno, man pages through bat |
| `~/.bashrc.d/41-completions.sh` | git, gh, kubectl, terraform, aws completion |
| `~/.bashrc.d/45-devtools.sh` | direnv, zoxide, fzf, bat and fd aliases |
| `~/.bashrc.d/50-prompt.sh`, `55-starship.sh` | Starship prompt, with a Git prompt as fallback |
| `~/.bashrc.d/60-aliases.sh` | Aliases |
| `~/.bashrc.d/65-hstr.sh` | History search on Ctrl-r |
| `~/.bashrc.d/99-local.sh` | Created once, never overwritten: machine-specific settings |
| `~/.config/starship.toml` | Prompt layout |

Every snippet checks that its tool exists, so a missing tool is skipped.
Tools are not installed from here.

## Use

```bash
chezmoi init --apply https://github.com/williamzujkowski/machine-rites.git
chezmoi diff     # what would change
chezmoi apply    # make it so
```

chezmoi replaces `~/.bashrc` and `~/.profile`. Lines an installer appended
to them are dropped on the next apply; put anything machine-specific in
`~/.bashrc.d/99-local.sh`.

## Check

```bash
tests/check.sh
```

Runs `bash -n` and shellcheck on every snippet and starts an interactive
shell in an empty home to prove the files load without error.

## License

MIT
