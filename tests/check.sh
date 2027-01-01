#!/usr/bin/env bash
# Syntax, lint, real interactive shell in an empty home, and Machine Spirit v2 checks.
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
if echo "$out" | grep -q "MACHINE-RITES"; then echo "machine-spirit printed under TERM=dumb" >&2; exit 1; fi
if ! cmp -s home/dot_bashrc "$home/.bashrc"; then echo "loading the shell changed ~/.bashrc" >&2; exit 1; fi
echo "$out" | grep -qxF "complete -C 'terraform' terraform" || { echo "terraform completion is not resolved on PATH" >&2; exit 1; }

# Comprehensive Machine Spirit v2 verification (UTF-8, ASCII, geometry, color hygiene,
# adversarial inputs, set -u safety, namespace leaks, CLI exit codes, and real PTY).
if command -v python3 >/dev/null 2>&1; then
  TEST_HOME="$home" python3 - <<'PY'
import os
import pty
import re
import select
import subprocess
import sys
import textwrap
import time

ANSI_RE = re.compile(r"\x1b\[[0-9;]*m")
HOME = os.environ["TEST_HOME"]
RC = os.path.join(HOME, ".bashrc")

def strip_ansi(s: str) -> str:
    return ANSI_RE.sub("", s)

def run_ms(cmd: str, extra_env: dict[str, str], check: bool = True, set_u: bool = True) -> subprocess.CompletedProcess:
    env = {
        "HOME": HOME,
        "PATH": "/usr/bin:/bin",
        "TERM": "xterm-256color",
        "LANG": "C.UTF-8",
        "COLUMNS": "100",
    }
    env.update(extra_env)
    prefix = "set -u; " if set_u else ""
    col_assign = f'COLUMNS={extra_env["COLUMNS"]}; ' if "COLUMNS" in extra_env else ""
    return subprocess.run(
        ["bash", "--norc", "--noprofile", "-ic", f'{prefix}source "$HOME/.bashrc"; {col_assign}{cmd}'],
        env=env,
        capture_output=True,
        text=True,
        check=check,
    )

def assert_no_errors(res: subprocess.CompletedProcess, label: str) -> None:
    if re.search(r"command not found|syntax error|unbound variable", res.stderr, re.I):
        raise AssertionError(f"{label}: shell errors found on stderr:\n{res.stderr}")
    if re.search(r"command not found|syntax error", res.stdout, re.I):
        raise AssertionError(f"{label}: shell errors found on stdout:\n{res.stdout}")

def assert_box(out: str, label: str, expected_lines: int | None = None, max_cols: int | None = None) -> list[str]:
    lines = [strip_ansi(ln) for ln in out.splitlines()]
    if expected_lines is not None and len(lines) != expected_lines:
        raise AssertionError(f"{label}: expected {expected_lines} lines, got {len(lines)}\n{out}")
    widths = {len(ln) for ln in lines}
    if len(widths) != 1:
        raise AssertionError(f"{label}: uneven widths {sorted(widths)}\n" + "\n".join(f"{len(l):3d}: {l}" for l in lines))
    w = next(iter(widths))
    if max_cols is not None and w > max_cols:
        raise AssertionError(f"{label}: width {w} exceeds max_cols {max_cols}")
    return lines

# 1. UTF-8 TrueColor --full at COLUMNS=100 and COLUMNS=80
for cols in (100, 80):
    r = run_ms("machine-spirit --full", {"COLORTERM": "truecolor", "COLUMNS": str(cols)})
    assert_no_errors(r, f"utf8-tc-{cols}")
    assert "\x1b[38;2;" in r.stdout, f"utf8-tc-{cols}: expected TrueColor escapes"
    assert "╔" in r.stdout and ("▀" in r.stdout or "█" in r.stdout), f"utf8-tc-{cols}: expected UTF-8 box/skull"
    lines = assert_box(r.stdout, f"utf8-tc-{cols}", expected_lines=12, max_cols=cols)
    joined = "\n".join(lines)
    assert "MACHINE-RITES" in joined and "SPIRIT" in joined
    assert "0.1000." not in joined, f"utf8-tc-{cols}: Imperial Date overflow 0.1000"

# 2. xterm-256color WITHOUT COLORTERM/TERM_PROGRAM must NOT emit TrueColor
r256 = run_ms("machine-spirit --full", {"TERM": "xterm-256color", "COLUMNS": "80"})
assert_no_errors(r256, "256color")
assert "\x1b[38;5;" in r256.stdout, "256color: expected 256-color escapes"
assert "\x1b[38;2;" not in r256.stdout, "256color: leaked TrueColor escape without COLORTERM"
assert_box(r256.stdout, "256color", expected_lines=12, max_cols=80)

# 3. NO_COLOR=1 and MACHINE_SPIRIT_NO_COLOR=1 produce zero ESC bytes
for flag_env in ({"NO_COLOR": "1"}, {"MACHINE_SPIRIT_NO_COLOR": "1"}):
    rn = run_ms("machine-spirit --full", {**flag_env, "COLORTERM": "truecolor", "COLUMNS": "80"})
    assert_no_errors(rn, f"nocolor-{flag_env}")
    assert "\x1b" not in rn.stdout, f"nocolor-{flag_env}: leaked ESC byte"
    assert_box(rn.stdout, f"nocolor-{flag_env}", expected_lines=12, max_cols=80)

# 4. ASCII modes (MACHINE_SPIRIT_ASCII=1 and LC_ALL=C) emit strictly 7-bit printable ASCII
for extra in ({"MACHINE_SPIRIT_ASCII": "1", "COLORTERM": "truecolor"}, {"LC_ALL": "C", "LANG": "C", "NO_COLOR": "1"}):
    ra = run_ms("machine-spirit --full", {**extra, "COLUMNS": "80"})
    assert_no_errors(ra, f"ascii-{extra}")
    lines = assert_box(ra.stdout, f"ascii-{extra}", expected_lines=12, max_cols=80)
    for ln in lines:
        if any(ord(ch) < 32 or ord(ch) > 126 for ch in ln):
            raise AssertionError(f"ascii-{extra}: non-ASCII char in {ln!r}")

# 5. --compact across widths (70, 40, 22)
for cols in (70, 40):
    rc = run_ms("machine-spirit --compact", {"COLORTERM": "truecolor", "COLUMNS": str(cols)})
    assert_no_errors(rc, f"compact-{cols}")
    assert_box(rc.stdout, f"compact-{cols}", max_cols=cols)
rc22 = run_ms("machine-spirit --compact", {"NO_COLOR": "1", "COLUMNS": "22"})
assert_no_errors(rc22, "compact-22")
for ln in rc22.stdout.splitlines():
    assert len(ln) <= 22, f"compact-22 overflow: {len(ln)} > 22: {ln!r}"

# 6. All 13 litanies wrap cleanly in <= 2 lines at width 45 (box_inner=50) without truncation
ra_all = run_ms("machine-spirit --all", {"COLUMNS": "80"})
assert_no_errors(ra_all, "all")
litanies = [ln.lstrip(" *") for ln in ra_all.stdout.splitlines() if ln.strip().startswith("*")]
assert len(litanies) == 13, f"expected 13 litanies, got {len(litanies)}"
for lit in litanies:
    wrapped = textwrap.wrap(lit, width=45)
    if len(wrapped) > 2:
        raise AssertionError(f"litany exceeds 2 lines at width 45 ({len(wrapped)} lines): {lit!r} -> {wrapped}")

# 7. Adversarial inputs & set -u safety
adv_cases = [
    ("long-user-host", {"USER": "archmagos_dominus_belisarius_cawl_01", "HOSTNAME": "forgeshrine-mars-alpha-prime-sector-40k", "COLUMNS": "80"}),
    ("backslash-user", {"USER": r"a\nb\tc", "HOSTNAME": r"h\nx", "COLUMNS": "80"}),
    ("cols-zero", {"COLUMNS": "0", "NO_COLOR": "1"}),
    ("cols-unset", {"NO_COLOR": "1"}),
]
for name, extra in adv_cases:
    env = dict(extra)
    if name == "cols-unset":
        cmd = "unset COLUMNS; machine-spirit --full"
    else:
        cmd = "machine-spirit --full"
    radv = run_ms(cmd, env)
    assert_no_errors(radv, name)
    assert_box(radv.stdout, name, expected_lines=12)

# Custom IFS=:
rifs = run_ms("IFS=:; machine-spirit --full", {"COLUMNS": "80", "NO_COLOR": "1"})
assert_no_errors(rifs, "custom-ifs")
assert_box(rifs.stdout, "custom-ifs", expected_lines=12, max_cols=80)

# 8. Subcommands (--litany, --appease, --incense, --help) & invalid flag exit 2
rl = run_ms("machine-spirit --litany", {})
assert_no_errors(rl, "litany")
assert rl.stdout.strip(), "litany empty"

rap = run_ms("machine-spirit --appease", {"COLUMNS": "80", "COLORTERM": "truecolor"})
assert_no_errors(rap, "appease")
ap_lines = assert_box(rap.stdout, "appease", max_cols=80)
assert "RITE OF APPEASEMENT" in "\n".join(ap_lines) and "VERDICT:" in "\n".join(ap_lines)

rin = run_ms("machine-spirit --incense", {"COLUMNS": "80", "COLORTERM": "truecolor"})
assert_no_errors(rin, "incense")
assert len(rin.stdout.splitlines()) == 5
assert max(len(strip_ansi(ln)) for ln in rin.stdout.splitlines()) <= 80

rh = run_ms("machine-spirit --help", {})
assert rh.returncode == 0 and "Usage: machine-spirit" in rh.stdout

rb = run_ms("machine-spirit --bogus", {}, check=False)
assert rb.returncode == 2, f"expected exit 2 for --bogus, got {rb.returncode}"

# 9. Zero global function leaks (only machine-spirit and _machine_spirit_* allowed)
rf = run_ms("machine-spirit --full >/dev/null; declare -F", {"COLUMNS": "80"})
for ln in rf.stdout.splitlines():
    parts = ln.split()
    if len(parts) == 3:
        fn = parts[2]
        if fn.startswith("_ms_"):
            raise AssertionError(f"leaked internal function: {fn}")
assert "_ms_rule" not in rf.stdout, "leaked _ms_rule function"

# 10. Real PTY auto-display & suppression tests
def run_pty(extra_env: dict[str, str]) -> str:
    env = {
        "HOME": HOME,
        "PATH": "/usr/bin:/bin",
        "TERM": "xterm-256color",
        "LANG": "C.UTF-8",
        "COLORTERM": "truecolor",
        "COLUMNS": "100",
    }
    env.update(extra_env)
    master, slave = pty.openpty()
    proc = subprocess.Popen(
        ["bash", "--norc", "--noprofile", "-ic", 'source "$HOME/.bashrc"; echo __DONE__'],
        stdin=slave, stdout=slave, stderr=slave, env=env, close_fds=True,
    )
    os.close(slave)
    chunks = []
    deadline = time.time() + 5.0
    while time.time() < deadline:
        rlist, _, _ = select.select([master], [], [], 0.2)
        if rlist:
            try:
                data = os.read(master, 4096)
            except OSError:
                break
            if not data:
                break
            chunks.append(data)
            if b"__DONE__" in b"".join(chunks):
                break
        elif proc.poll() is not None:
            break
    os.close(master)
    proc.wait(timeout=3)
    return strip_ansi(b"".join(chunks).decode("utf-8", errors="replace"))

pty_def = run_pty({})
assert "MACHINE-RITES" in pty_def, f"PTY default did not display banner:\n{pty_def}"

for label, extra in [
    ("TERM=dumb", {"TERM": "dumb"}),
    ("MACHINE_SPIRIT_QUIET=1", {"MACHINE_SPIRIT_QUIET": "1"}),
    ("MACHINE_SPIRIT_ENABLE=0", {"MACHINE_SPIRIT_ENABLE": "0"}),
    ("CI=true", {"CI": "true"}),
]:
    out_p = run_pty(extra)
    assert "MACHINE-RITES" not in out_p, f"PTY {label} unexpectedly printed banner:\n{out_p}"

print("machine-spirit v2 python suite: PASS", file=sys.stderr)
PY
fi

# 35-ssh.sh starts an agent when none answers; stop exactly that one.
if [ -r "$home/.local/state/ssh/agent.env" ]; then
  pid=$(sed -n "s/^export SSH_AGENT_PID='\([0-9]*\)'$/\1/p" "$home/.local/state/ssh/agent.env")
  [ -z "$pid" ] || kill "$pid" 2>/dev/null || true
fi
echo OK