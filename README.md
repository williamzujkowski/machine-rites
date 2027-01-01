<p align="center">
  <img src="assets/header.png" alt="machine-rites — Appease the Machine Spirit, apply the dotfiles" width="100%">
</p>

# machine-rites

> Modular, ShellCheck-verified Bash dotfiles and Starship prompt configuration applied with chezmoi — zero installers, zero surprise `~/.bashrc` edits.

[![License: MIT](https://img.shields.io/github/license/williamzujkowski/machine-rites)](LICENSE) [![CI](https://github.com/williamzujkowski/machine-rites/actions/workflows/ci.yml/badge.svg)](https://github.com/williamzujkowski/machine-rites/actions/workflows/ci.yml)

---

## Table of Contents

- [About](#about)
- [Features](#features)
- [Tech Stack](#tech-stack)
- [Architecture](#architecture)
- [Project Structure](#project-structure)
- [Getting Started](#getting-started)
- [Configuration](#configuration)
- [Security](#security)
- [How to Contribute](#how-to-contribute)
- [What's Next](#whats-next)
- [License](#license)
- [Acknowledgements](#acknowledgements)
- [Author](#author)

---

## About

`machine-rites` holds a personal Bash environment and Starship prompt layout designed to be applied identically across Linux workstations and servers using [chezmoi](https://www.chezmoi.io/). It solves the usual drift problem of hand-edited `~/.bashrc` files where installers append version-pinned lines, secrets leak into plain text, and a single missing CLI tool breaks shell startup.

It is built for developers and homelab operators who want a predictable, fast, auditable shell configuration that stays strictly inside `$HOME`. Every snippet is self-guarded: if a tool is missing on a host, its snippet is quietly skipped instead of throwing errors.

Earlier versions of this repository carried bootstrap scripts, package installers, and a larger test harness. Machine setup now lives in configuration management (for example, Ansible), leaving `machine-rites` focused strictly on home-directory files. The previous tree remains preserved in Git history under tag `v2-bootstrap`.

---

## Features

| Feature | Description |
| - | - |
| Modular ordered startup | Splits shell configuration into numbered `~/.bashrc.d/*.sh` snippets sourced in deterministic order. |
| Graceful tool skipping | Guards every optional CLI integration so missing tools never break interactive startup. |
| Managed secrets loading | Exports environment variables from `pass` entries under a configurable prefix, with a locked-down local fallback. |
| Persistent SSH agent reuse | Shares one `ssh-agent` across terminals while preserving an existing desktop session's agent. |
| Starship prompt with fallback | Loads a custom Starship layout when installed and falls back to a Git-aware Bash prompt otherwise. |
| Machine-local override isolation | Creates a private `~/.bashrc.d/99-local.sh` once and never overwrites it on subsequent applies. |
| Machine Spirit terminal greeting | Displays a zero-fork pure-Bash 40k split-bone/steel cog-skull, live Imperial Date, `COGITATION` micro-gauge, context-aware Machine Spirit moods, and bureaucratic litanies on interactive TTYs (~2.5 ms), plus `--appease` local purity-seal audits. |
| Clean-room CI verification | Lints every snippet with `bash -n` and ShellCheck, then proves startup succeeds in an empty `HOME`. |

---

## Tech Stack

- **Shell:** Bash (interactive startup), POSIX-guarded `~/.profile`
- **Dotfile manager:** [chezmoi](https://www.chezmoi.io/) (`.chezmoiroot` set to `home/`)
- **Prompt:** [Starship](https://starship.rs/) with `git-sh-prompt` fallback
- **Optional CLI integrations:** `mise`, `pass`, `ssh-agent`, `uv`, `cargo`, `deno`, `direnv`, `zoxide`, `fzf`, `bat` (`batcat`), `fd` (`fdfind`), `hstr`, `git`, `gh`, `kubectl`, `docker`, `terraform`, `aws`
- **Testing & CI:** `bash -n`, [ShellCheck](https://www.shellcheck.net/) (`--severity=warning`), GitHub Actions (`ubuntu-24.04`), [Gitleaks](https://github.com/gitleaks/gitleaks)

---

## Architecture

```mermaid
flowchart TB
    Repo["machine-rites<br/>.chezmoiroot = home/"] -->|"chezmoi apply"| Profile["~/.profile<br/>Login PATH + source .bashrc"]
    Repo -->|"chezmoi apply"| Bashrc["~/.bashrc<br/>Interactive guard + loop"]
    Repo -->|"chezmoi apply (once)"| Local["~/.bashrc.d/99-local.sh<br/>0600 machine overrides"]
    Repo -->|"chezmoi apply"| StarshipCfg["~/.config/starship.toml"]

    Profile --> Bashrc
    Bashrc --> S1["00-10<br/>Hygiene & bash-completion"]
    S1 --> S2["20-35<br/>mise, pass secrets, ssh-agent"]
    S2 --> S3["40-45<br/>Tools, completions, devtools"]
    S3 --> S4["50-55<br/>Starship / Git prompt fallback"]
    S4 --> S5["60-65<br/>Aliases & hstr history"]
    S5 --> Local
    Local --> Spirit["z0-machine-spirit.sh<br/>40k cog-skull + telemetry + litany"]

    S2 -.->|"optional"| ExtSec["pass / ~/.config/secrets.env"]
    S2 -.->|"state"| AgentState[("~/.local/state/ssh/agent.env")]
    S4 -.->|"reads"| StarshipCfg
    S3 -.->|"dynamic PATH"| ExtTools["uv, gh, kubectl, terraform, aws, ..."]
    Spirit -.->|"reads"| ProcFS["/proc/uptime, /proc/loadavg, /proc/meminfo"]
```

State is minimal and stays in XDG paths: `35-ssh.sh` persists the active socket in `~/.local/state/ssh/agent.env`, and `create_private_99-local.sh` seeds `~/.bashrc.d/99-local.sh` once for host-specific settings. Every external integration is optional and guarded with `command -v` or file-existence checks, so the shell boots cleanly even on a bare container or fresh VM. Keeping `~/.bashrc` immutable prevents drift — for example, `41-completions.sh` resolves `terraform` dynamically on `PATH` instead of letting `terraform -install-autocomplete` append a version-pinned line that `chezmoi` would revert.

---

## Project Structure

```text
machine-rites/
├── .chezmoiroot                    # Points chezmoi at home/
├── .github/workflows/ci.yml        # Runs tests/check.sh and gitleaks on push/PR
├── assets/
│   └── header.png                  # Repository banner
├── home/                           # Managed $HOME source tree
│   ├── dot_bashrc                  # Interactive guard; sources ~/.bashrc.d/*.sh
│   ├── dot_profile                 # Login PATH and Bash sourcing
│   ├── dot_bashrc.d/               # Ordered modular shell snippets
│   └── dot_config/
│       └── starship.toml           # Starship prompt configuration
├── tests/
│   └── check.sh                    # Syntax, ShellCheck, and empty-HOME load test
├── LICENSE                         # MIT License
└── README.md
```

### Managed `$HOME` targets

| Target | Purpose |
| - | - |
| `~/.bashrc` | Exits if non-interactive; sources every readable `~/.bashrc.d/*.sh` in order |
| `~/.profile` | Sources `~/.bashrc` under Bash and prepends `~/bin` and `~/.local/bin` to `PATH` |
| `~/.bashrc.d/00-hygiene.sh` | History limits (`100k`/`200k`), `shopt` defaults, `umask 027`, XDG vars, `PATH` |
| `~/.bashrc.d/10-bash-completion.sh` | Loads system `bash-completion` when not in POSIX mode |
| `~/.bashrc.d/20-mise.sh` | Activates `~/.local/bin/mise` for managed Node and Python runtimes |
| `~/.bashrc.d/30-secrets.sh` | Exports `pass` entries under `$PASS_PREFIX` (default `personal`); legacy `secrets.env` fallback |
| `~/.bashrc.d/35-ssh.sh` | Reuses one `ssh-agent` via XDG state; preserves an active desktop agent |
| `~/.bashrc.d/40-tools.sh` | `uv` completion, Cargo and Deno env files, `batcat` `MANPAGER` |
| `~/.bashrc.d/41-completions.sh` | `git`, `gh`, `kubectl`, `docker`, `terraform` (dynamic `PATH`), and `aws` completions |
| `~/.bashrc.d/45-devtools.sh` | `direnv`, `zoxide`, `fzf`, `batcat`/`fdfind` aliases, Python/Git shortcuts, `EDITOR`/`VISUAL` |
| `~/.bashrc.d/50-prompt.sh` | Git-aware Bash prompt fallback (skipped when Starship is present) |
| `~/.bashrc.d/55-starship.sh` | Enables Starship using `$STARSHIP_CONFIG` |
| `~/.bashrc.d/60-aliases.sh` | Listing, Git, navigation, safety (`-i`), and `dotfiles-diff`/`dotfiles-apply` aliases |
| `~/.bashrc.d/65-hstr.sh` | Appends `ignorespace` to `HISTCONTROL`, syncs history, binds `Ctrl-r` to `hstr` |
| `~/.bashrc.d/99-local.sh` | Created once (`0600`), never overwritten: machine-specific overrides |
| `~/.bashrc.d/z0-machine-spirit.sh` | Zero-fork 40k split-skull greeting, Imperial Date, `COGITATION` gauge, 12-state spirit persona, `--appease` audit, and `machine-spirit` command |
| `~/.config/starship.toml` | Prompt layout for Git, languages, cloud/infra contexts, duration, battery, and status |

---

## Getting Started

### Prerequisites

- **Bash** (interactive shell)
- **[chezmoi](https://www.chezmoi.io/)** and **git** (to apply dotfiles)
- **[ShellCheck](https://www.shellcheck.net/)** (only needed to run `tests/check.sh`)

> No package installer runs from this repo — install optional tools (`starship`, `mise`, `fzf`, `pass`, etc.) via your OS package manager or configuration management.

### Apply with chezmoi

```bash
chezmoi init --apply https://github.com/williamzujkowski/machine-rites.git
chezmoi diff     # preview changes without writing
chezmoi apply    # apply updates
```

> `chezmoi` replaces `~/.bashrc` and `~/.profile` whole. Lines appended by third-party installers will be removed on the next apply — put machine-specific exports or aliases in `~/.bashrc.d/99-local.sh`.

Summon the Machine Spirit greeting anytime with:

```bash
machine-spirit             # auto-selects full or compact layout
machine-spirit --full      # split-skull Opus Mechanicus + Cogitator panel
machine-spirit --compact   # condensed Gothic box for narrow panes
machine-spirit --litany    # single first-person Machine Spirit whisper
machine-spirit --all       # print all 13 litanies
machine-spirit --appease   # local purity-seal dotfiles audit (alias: --blessing)
machine-spirit --incense   # virtual censer palette cleanser
```

### Clone locally for editing

```bash
git clone https://github.com/williamzujkowski/machine-rites.git
cd machine-rites
```

### Run the tests

```bash
tests/check.sh
```

This runs `bash -n` and `shellcheck -s bash --severity=warning` on every shell file, then spawns an interactive Bash session inside a temporary empty `HOME` with a stub `terraform` binary to verify clean startup (`LOADED-0`), no missing-command or unbound-variable errors, an untouched `~/.bashrc`, dynamic `complete -C 'terraform' terraform` resolution, and Machine Spirit v2 rendering (UTF-8/ASCII, color hygiene, box widths, adversarial inputs, namespace cleanliness, CLI subcommands, and PTY auto-display guards).

---

## Configuration

| Variable / Path | Required | Default | Description |
| - | - | - | - |
| `PASS_PREFIX` | no | `personal` | Prefix queried by `pass find` in `30-secrets.sh` for auto-exported environment variables |
| `XDG_CONFIG_HOME` | no | `~/.config` | Base path for `starship.toml` and legacy `secrets.env` |
| `XDG_DATA_HOME` | no | `~/.local/share` | Exported by `00-hygiene.sh` for user data files |
| `XDG_STATE_HOME` | no | `~/.local/state` | Base path for persisted `ssh/agent.env` |
| `XDG_CACHE_HOME` | no | `~/.cache` | Exported by `00-hygiene.sh` for cache files |
| `STARSHIP_CONFIG` | no | `~/.config/starship.toml` | Path passed to Starship in `55-starship.sh` |
| `EDITOR` / `VISUAL` | no | `vim` / `$EDITOR` | Default editors exported by `45-devtools.sh` |
| `~/.bashrc.d/99-local.sh` | no | created once (`0600`) | Untracked, machine-specific overrides never overwritten by `chezmoi apply` |
| `MACHINE_SPIRIT_QUIET` | no | `0` | Set to `1` (e.g., in `99-local.sh`) to suppress auto-display while keeping the `machine-spirit` command |
| `MACHINE_SPIRIT_ENABLE` | no | `1` | Set to `0` to disable auto-display on shell startup |
| `MACHINE_SPIRIT_ONCE` | no | `0` | Set to `1` to display only once per session (via exported `_MACHINE_SPIRIT_SHOWN` sentinel) |
| `MACHINE_SPIRIT_MODE` | no | `auto` | `auto` (`full` when `COLUMNS >= 80`, else `compact`), `full`, or `compact` |
| `MACHINE_SPIRIT_THEME` | no | `auto` | `auto` (detects light backgrounds via `COLORFGBG`), `dark`, `light`, or `ansi` (16-color) |
| `MACHINE_SPIRIT_ASCII` | no | `0` | Set to `1` to force pure-ASCII Gothic borders and colored split-skull art (auto-enabled on non-UTF-8 locales) |
| `MACHINE_SPIRIT_NO_COLOR` / `NO_COLOR` | no | unset | Set to `1` / non-empty to disable ANSI color escapes |
| `~/.config/secrets.env` | no | absent | Legacy plaintext `KEY=value` fallback (`chmod 600` enforced on read when present) |
| `~/.local/state/ssh/agent.env` | no | generated on demand | Stores `SSH_AUTH_SOCK` (and `SSH_AGENT_PID` when started by `35-ssh.sh`) |

---

## Security

- **No secrets in Git:** `.github/workflows/ci.yml` runs Gitleaks across full repository history (`fetch-depth: 0`) on every push and pull request.
- **`pass` integration & fallback (`30-secrets.sh`):** Exports only the first line of each entry under `$PASS_PREFIX` and normalizes variable names. When the legacy `~/.config/secrets.env` file exists, it applies `chmod 600`, skips comments/blank lines, strips matching quotes, and exports only valid shell identifiers (`^[A-Za-z_][A-Za-z0-9_]*$`).
- **Restrictive permissions:** `00-hygiene.sh` sets `umask 027`; `35-ssh.sh` writes `agent.env` atomically under `umask 077` via `mktemp` + `mv -f`; `create_private_99-local.sh` is managed with chezmoi's `private_` attribute (`0600`).
- **Key generation caveat:** The opt-in helper function `ensure_ssh_key` in `35-ssh.sh` invokes `ssh-keygen -N ""` (no passphrase). It is never called automatically; if you need a passphrase-protected key, run `ssh-keygen` directly.
- **Reporting vulnerabilities:** Please open a private [GitHub Security Advisory](https://github.com/williamzujkowski/machine-rites/security/advisories) or contact the maintainer listed in [Author](#author).

---

## How to Contribute

1. Fork the repository and create a branch from `main`.
2. Keep changes scoped to `$HOME` dotfiles — package installers and host provisioning are intentionally out of scope.
3. Follow Conventional Commits (e.g., `fix(bash): ...`, `docs(readme): ...`).
4. Run `tests/check.sh` locally and ensure it exits `0` with `OK`.
5. Open a pull request describing the change; open an issue first for larger reorganizations.

---

## What's Next

See [open issues](https://github.com/williamzujkowski/machine-rites/issues) for current priorities. New tool integrations follow the existing numbered `~/.bashrc.d/` pattern with `command -v` guards and stay covered by `tests/check.sh`.

---

## License

Released under the [MIT License](LICENSE) — free to use, modify, and redistribute with attribution and no warranty.

---

## Acknowledgements

- [chezmoi](https://www.chezmoi.io/) for idempotent dotfile management
- [Starship](https://starship.rs/) for the cross-shell prompt
- [ShellCheck](https://www.shellcheck.net/) and [Gitleaks](https://github.com/gitleaks/gitleaks) for keeping CI honest
- The Adeptus Mechanicus of Warhammer 40,000 for the naming inspiration

---

## Author

**William Zujkowski**

- GitHub: [@williamzujkowski](https://github.com/williamzujkowski)
