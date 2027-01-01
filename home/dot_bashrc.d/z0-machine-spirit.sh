#!/usr/bin/env bash
# shellcheck shell=bash
# Warhammer 40k Adeptus Mechanicus "Machine Spirit" terminal greeting.
# Pure Bash (zero external commands in hot path). Sourced after 99-local.sh
# so per-machine overrides (MACHINE_SPIRIT_QUIET, MACHINE_SPIRIT_MODE, etc.)
# take effect. Summon anytime with: machine-spirit [--full|--compact|--litany|--all]

_machine_spirit_read_line() {
  local path="$1" line=""
  [[ -r "$path" ]] || return 1
  IFS= read -r line < "$path" || [[ -n "$line" ]] || return 1
  printf '%s' "$line"
}

_machine_spirit_uptime() {
  local raw secs days hrs mins out=""
  raw=$(_machine_spirit_read_line /proc/uptime) || { printf 'unknown'; return; }
  secs="${raw%%.*}"
  [[ "$secs" =~ ^[0-9]+$ ]] || { printf 'unknown'; return; }
  days=$(( secs / 86400 ))
  hrs=$(( (secs % 86400) / 3600 ))
  mins=$(( (secs % 3600) / 60 ))
  (( days > 0 )) && out+="${days}d "
  (( hrs > 0 || days > 0 )) && out+="${hrs}h "
  out+="${mins}m"
  printf '%s' "$out"
}

_machine_spirit_mem() {
  local key val _unit total_kb=0 avail_kb=0 used_kb pct used_gi total_gi
  [[ -r /proc/meminfo ]] || { printf 'unknown'; return; }
  while read -r key val _unit; do
    case "$key" in
      MemTotal:) total_kb="$val" ;;
      MemAvailable:) avail_kb="$val" ;;
    esac
    (( total_kb > 0 && avail_kb > 0 )) && break
  done < /proc/meminfo
  if (( total_kb <= 0 )); then
    printf 'unknown'
    return
  fi
  used_kb=$(( total_kb - avail_kb ))
  pct=$(( used_kb * 100 / total_kb ))
  printf -v used_gi '%d.%d' $(( used_kb / 1048576 )) $(( (used_kb % 1048576) * 10 / 1048576 ))
  printf -v total_gi '%d.%d' $(( total_kb / 1048576 )) $(( (total_kb % 1048576) * 10 / 1048576 ))
  printf '%s/%s GiB (%d%%)' "$used_gi" "$total_gi" "$pct"
}

_machine_spirit_wrap() {
  local text="$1" width="$2" word line=""
  local -a words
  read -r -a words <<< "$text"
  for word in "${words[@]}"; do
    if [[ -z "$line" ]]; then
      line="$word"
    elif (( ${#line} + 1 + ${#word} <= width )); then
      line+=" $word"
    else
      printf '%s\n' "$line"
      line="$word"
    fi
  done
  [[ -n "$line" ]] && printf '%s\n' "$line"
}

_machine_spirit_pad_line() {
  # Print: border + content + spaces up to inner_width + border
  local visible_len="$1" inner_width="$2" content="$3" bcol="$4" rst="$5" bar="$6"
  local pad=$(( inner_width - visible_len ))
  local spaces=""
  (( pad > 0 )) && printf -v spaces '%*s' "$pad" ''
  printf '%b%s%b%b%s%b%s%b\n' "$bcol" "$bar" "$rst" "$content" "$spaces" "$bcol" "$bar" "$rst"
}

# shellcheck disable=SC2120  # Public interactive command accepts optional flags.
machine-spirit() {
  local mode="auto"
  case "${1:-}" in
    --full|-f)    mode="full" ;;
    --compact|-c) mode="compact" ;;
    --litany|-l)  mode="litany" ;;
    --all|-a)     mode="all" ;;
    --help|-h)
      printf 'Usage: machine-spirit [--full|--compact|--litany|--all]\n'
      return 0
      ;;
  esac

  local -a litanies=(
    "Form 00-H: Your shell history is retained (100k lines). The Administratum forgets nothing."
    "Notice: Appending to ~/.bashrc by hand is heresy. File Petition 99-local.sh instead."
    "Ritual Complete: All snippets blessed by ShellCheck. Zero unbound variables tolerated."
    "Advisory: Do not anger the Machine Spirit with 'terraform -install-autocomplete'."
    "Directive 30-S: Secrets rest sealed within pass. Plaintext scrolls invite excommunication."
    "Cogitator Whisper: One ssh-agent serves all terminals. Duplication wastes sacred RAM."
    "Litany of Caution: rm is aliased to rm -i. Mercy is granted only once per invocation."
    "Administratum Memo: Missing optional tools are skipped silently. No panic rituals logged."
    "Status: The incense was virtual, the dots were real, and chezmoi reported zero drift."
    "Warning: Your ~/.bashrc is immutable scripture. Submit changes via pull request, acolyte."
    "Sacred Truth: It loads in an empty HOME in CI. If it fails here, blame 99-local.sh."
    "Bureaucratic Decree: File Form 41-C in triplicate before questioning tab completion."
    "Machine Spirit Note: Fallback git-sh-prompt detected? Install starship, dear heretic."
    "Compliance Log: umask 027 is active. Group-writable dotfiles void the warranty."
    "Triage Bulletin: Restarting it did not work. Consult the sacred scroll (man) instead."
    "Orbital Fax: Your prior shell exited 0. The Omnissiah is cautiously, mildly impressed."
    "Requisition Denied: Package installers were exiled in v2-bootstrap. Summon Ansible."
    "Vox Intercept: Ctrl-r summons hstr. The past is searchable; your excuses are not."
  )

  if [[ "$mode" == "all" ]]; then
    local l
    for l in "${litanies[@]}"; do
      printf '  * %s\n' "$l"
    done
    return 0
  fi

  local idx=$(( RANDOM % ${#litanies[@]} ))
  local litany="${litanies[$idx]}"
  if [[ "$mode" == "litany" ]]; then
    printf '%s\n' "$litany"
    return 0
  fi

  # Color detection: honor NO_COLOR and MACHINE_SPIRIT_NO_COLOR
  local c_brass="" c_crimson="" c_ivory="" c_cyan="" c_green="" c_slate="" c_bold="" c_rst=""
  if [[ -z "${NO_COLOR:-}" && "${MACHINE_SPIRIT_NO_COLOR:-0}" != "1" && "${TERM:-}" != "dumb" ]]; then
    local is_truecolor=0
    case "${COLORTERM:-}" in
      truecolor|24bit) is_truecolor=1 ;;
    esac
    if (( is_truecolor == 0 )) && command -v tput >/dev/null 2>&1; then
      local ncols
      ncols=$(tput colors 2>/dev/null || echo 0)
      [[ "$ncols" =~ ^[0-9]+$ ]] && (( ncols >= 256 )) && is_truecolor=1
    fi
    if (( is_truecolor )); then
      c_brass='\033[38;2;212;168;83m'
      c_crimson='\033[38;2;214;79;79m'
      c_ivory='\033[38;2;228;220;200m'
      c_cyan='\033[38;2;86;214;224m'
      c_green='\033[38;2;132;224;162m'
      c_slate='\033[38;2;118;131;144m'
      c_bold='\033[1m'
      c_rst='\033[0m'
    else
      c_brass='\033[33m'
      c_crimson='\033[31m'
      c_ivory='\033[37m'
      c_cyan='\033[36m'
      c_green='\033[32m'
      c_slate='\033[90m'
      c_bold='\033[1m'
      c_rst='\033[0m'
    fi
  fi

  # UTF-8 vs ASCII detection
  local use_utf8=1
  if [[ "${MACHINE_SPIRIT_ASCII:-0}" == "1" ]]; then
    use_utf8=0
  else
    case "${LC_ALL:-${LC_CTYPE:-${LANG:-}}}" in
      *UTF-8*|*utf8*) use_utf8=1 ;;
      *) use_utf8=0 ;;
    esac
  fi

  # Box glyphs (all strictly single-cell width)
  local tl tr bl br hbar vbar ml mr
  if (( use_utf8 )); then
    tl='╭'; tr='╮'; bl='╰'; br='╯'; hbar='─'; vbar='│'; ml='├'; mr='┤'
  else
    tl='+'; tr='+'; bl='+'; br='+'; hbar='-'; vbar='|'; ml='+'; mr='+'
  fi

  # Gather lightweight host telemetry (pure procfs/builtins)
  local host="${HOSTNAME:-unknown}"
  host="${host%%.*}"
  local user="${USER:-acolyte}"
  local bash_ver="${BASH_VERSINFO[0]}.${BASH_VERSINFO[1]}"
  local kernel="linux"
  local osrel
  if osrel=$(_machine_spirit_read_line /proc/sys/kernel/osrelease); then
    kernel="${osrel%%-*}"
  fi
  local up_str load_raw load1="0.00" mem_str
  up_str=$(_machine_spirit_uptime)
  if load_raw=$(_machine_spirit_read_line /proc/loadavg); then
    load1="${load_raw%% *}"
  fi
  mem_str=$(_machine_spirit_mem)

  # Dynamic Machine Spirit mood from real host state
  local uptime_secs=0 mem_pct=0 spirit_txt="APPEASED (LOADED-0)" spirit_col="$c_green"
  local up_raw
  if up_raw=$(_machine_spirit_read_line /proc/uptime); then
    uptime_secs="${up_raw%%.*}"
    [[ "$uptime_secs" =~ ^[0-9]+$ ]] || uptime_secs=0
  fi
  if [[ "$mem_str" =~ \(([0-9]+)%\) ]]; then
    mem_pct="${BASH_REMATCH[1]}"
  fi
  local load_int="${load1%%.*}"
  [[ "$load_int" =~ ^[0-9]+$ ]] || load_int=0

  if (( mem_pct >= 85 || load_int >= 8 )); then
    spirit_txt="AGITATED (HIGH LOAD)"
    spirit_col="$c_crimson"
  elif (( uptime_secs > 0 && uptime_secs < 600 )); then
    spirit_txt="NEWLY AWAKENED"
    spirit_col="$c_cyan"
  elif (( uptime_secs >= 2592000 )); then
    spirit_txt="VENERABLE & STOIC"
    spirit_col="$c_brass"
  elif [[ -n "${SSH_CONNECTION:-}" ]]; then
    spirit_txt="ANSWERING VOX-LINK"
    spirit_col="$c_cyan"
  fi

  # Determine terminal width and mode
  local cols="${COLUMNS:-}"
  if [[ -z "$cols" || ! "$cols" =~ ^[0-9]+$ ]]; then
    if command -v tput >/dev/null 2>&1; then
      cols=$(tput cols 2>/dev/null || echo 80)
    else
      cols=80
    fi
  fi
  [[ "$cols" =~ ^[0-9]+$ ]] || cols=80

  if [[ "$mode" == "auto" ]]; then
    case "${MACHINE_SPIRIT_MODE:-auto}" in
      compact) mode="compact" ;;
      full)    mode="full" ;;
      *)
        if (( cols >= 80 )); then
          mode="full"
        else
          mode="compact"
        fi
        ;;
    esac
  fi

  # Helper to build horizontal rule
  _ms_rule() {
    local n="$1" s=""
    local i
    for (( i = 0; i < n; i++ )); do s+="$hbar"; done
    printf '%s' "$s"
  }

  if [[ "$mode" == "compact" ]]; then
    local inner=$(( cols - 4 ))
    (( inner > 68 )) && inner=68
    (( inner < 42 )) && inner=42
    local rule
    rule=$(_ms_rule "$inner")
    local head_plain="++ MACHINE-RITES :: ${host} :: ${spirit_txt}"
    if (( ${#head_plain} > inner - 2 )); then
      head_plain="${head_plain:0:inner-2}"
    fi
    local head_vis=" ${head_plain}"
    local head_col=" ${c_brass}${c_bold}++ MACHINE-RITES${c_rst}${c_slate} :: ${c_cyan}${host}${c_slate} :: ${spirit_col}${spirit_txt}${c_rst}"
    if (( ${#head_plain} >= inner - 2 )); then
      head_col=" ${c_ivory}${head_plain}${c_rst}"
    fi

    printf '%b%s%s%s%b\n' "$c_slate" "$tl" "$rule" "$tr" "$c_rst"
    _machine_spirit_pad_line "${#head_vis}" "$inner" "$head_col" "$c_slate" "$c_rst" "$vbar"
    local wline
    while IFS= read -r wline; do
      local lv=" ${wline}"
      _machine_spirit_pad_line "${#lv}" "$inner" " ${c_ivory}${wline}${c_rst}" "$c_slate" "$c_rst" "$vbar"
    done < <(_machine_spirit_wrap "$litany" "$(( inner - 2 ))")
    printf '%b%s%s%s%b\n' "$c_slate" "$bl" "$rule" "$br" "$c_rst"
    return 0
  fi

  # Full mode: Opus Mechanicus Cog-Skull (25 cols wide x 12 lines tall) + framed Cogitator readout
  local -a skull_lines
  if (( use_utf8 )); then
    skull_lines=(
      "        ${c_brass}▀██▀ ▀██▀${c_rst}        "
      "    ${c_brass}▄██▀${c_ivory}▄▄█████▄▄${c_brass}▀██▄${c_rst}    "
      "   ${c_brass}▀██${c_ivory}█████████████${c_brass}██▀${c_rst}   "
      "  ${c_brass}▄██${c_ivory}███████████████${c_brass}██▄${c_rst}  "
      " ${c_brass}████${c_ivory}██${c_slate}▄▄▄▄${c_ivory}███${c_cyan}▄▓▓▄${c_ivory}██${c_brass}████${c_rst} "
      " ${c_brass}▀███${c_ivory}██${c_slate}████${c_ivory}███${c_cyan}▓██▓${c_ivory}██${c_brass}███▀${c_rst} "
      "  ${c_brass}▀██${c_ivory}██${c_slate}▀▀▀▀${c_ivory}█${c_slate}▄${c_ivory}█${c_cyan}▀▓▓▀${c_ivory}██${c_brass}██▀${c_rst}  "
      "   ${c_brass}▄██${c_ivory}█████${c_slate}▀█▀${c_ivory}█████${c_brass}██▄${c_rst}   "
      "    ${c_brass}▀██${c_ivory}▀▀█▄█▄█▄█▀▀${c_brass}██▀${c_rst}    "
      "     ${c_brass}▀██${c_ivory}█ █ █ █${c_brass}██▀${c_crimson}▄██${c_rst}    "
      "       ${c_brass}▀███▀███▀${c_crimson}  ▐█${c_rst}     "
      "        ${c_brass}▀▀   ▀▀${c_crimson}   ▐▌${c_rst}     "
    )
  else
    skull_lines=(
      "        [##] [##]        "
      "    .##.========-.##.    "
      "    '##/##########\\##'   "
      "   .##|############|##.  "
      "  ####|## ____ ##/O\\###  "
      " '###|##|    |##|*|###'  "
      "   '##\\#\\____/#\\_/###'   "
      "   .##\\####^^####/##.    "
      "    '##\\##=|=|=|##/##'   "
      "     '##|_|_|_|_|##'[#]  "
      "       '###'###'    ||   "
      "        ''   ''     ||   "
    )
  fi

  local box_inner=50
  # Keep the box tidy inside 80 columns (25 + 1 + 52 = 78)
  if (( cols >= 88 )); then
    box_inner=54
  fi
  local rule
  rule=$(_ms_rule "$box_inner")

  # Prepare wrapped litany lines (max 2-3 lines inside box)
  local -a lit_lines=()
  local wl
  while IFS= read -r wl; do
    lit_lines+=("$wl")
  done < <(_machine_spirit_wrap "$litany" "$(( box_inner - 4 ))")

  # Build right-side framed panel lines (exactly 12 lines to match the skull!)
  local -a panel_lines=()
  local title_plain=" ++ ADEPTUS MECHANICUS :: MACHINE-RITES ++"
  local title_col=" ${c_crimson}${c_bold}++${c_rst} ${c_brass}${c_bold}ADEPTUS MECHANICUS${c_rst} ${c_slate}::${c_rst} ${c_ivory}${c_bold}MACHINE-RITES${c_rst} ${c_crimson}${c_bold}++${c_rst}"

  local v_plain="  VESSEL      ${host} (${kernel})"
  local v_col="  ${c_slate}VESSEL${c_rst}      ${c_cyan}${host}${c_rst} ${c_slate}(${kernel})${c_rst}"

  local a_plain="  ACOLYTE     ${user}  |  bash ${bash_ver}"
  local a_col="  ${c_slate}ACOLYTE${c_rst}     ${c_ivory}${user}${c_rst}  ${c_slate}|${c_rst}  ${c_ivory}bash ${bash_ver}${c_rst}"

  local u_plain="  VIGIL       ${up_str}  |  LOAD ${load1}"
  local u_col="  ${c_slate}VIGIL${c_rst}       ${c_ivory}${up_str}${c_rst}  ${c_slate}|${c_rst}  ${c_slate}LOAD${c_rst} ${c_ivory}${load1}${c_rst}"

  local m_plain="  COGITATION  ${mem_str}"
  local m_col="  ${c_slate}COGITATION${c_rst}  ${c_ivory}${mem_str}${c_rst}"

  local s_plain="  SPIRIT      ${spirit_txt}"
  local s_col="  ${c_slate}SPIRIT${c_rst}      ${spirit_col}${c_bold}${spirit_txt}${c_rst}"

  # Truncate dynamic plain fields safely if extremely long
  local _max=$(( box_inner - 1 ))
  if (( ${#v_plain} > _max )); then
    v_plain="${v_plain:0:_max}"
    v_col="  ${c_slate}VESSEL${c_rst}      ${c_cyan}${v_plain:14}${c_rst}"
  fi

  panel_lines+=( "$(printf '%b%s%s%s%b' "$c_slate" "$tl" "$rule" "$tr" "$c_rst")" )
  panel_lines+=( "$(_machine_spirit_pad_line "${#title_plain}" "$box_inner" "$title_col" "$c_slate" "$c_rst" "$vbar")" )
  panel_lines+=( "$(printf '%b%s%s%s%b' "$c_slate" "$ml" "$rule" "$mr" "$c_rst")" )
  panel_lines+=( "$(_machine_spirit_pad_line "${#v_plain}" "$box_inner" "$v_col" "$c_slate" "$c_rst" "$vbar")" )
  panel_lines+=( "$(_machine_spirit_pad_line "${#a_plain}" "$box_inner" "$a_col" "$c_slate" "$c_rst" "$vbar")" )
  panel_lines+=( "$(_machine_spirit_pad_line "${#u_plain}" "$box_inner" "$u_col" "$c_slate" "$c_rst" "$vbar")" )
  panel_lines+=( "$(_machine_spirit_pad_line "${#m_plain}" "$box_inner" "$m_col" "$c_slate" "$c_rst" "$vbar")" )
  panel_lines+=( "$(_machine_spirit_pad_line "${#s_plain}" "$box_inner" "$s_col" "$c_slate" "$c_rst" "$vbar")" )
  panel_lines+=( "$(printf '%b%s%s%s%b' "$c_slate" "$ml" "$rule" "$mr" "$c_rst")" )

  # Fit up to 2 litany lines cleanly inside rows 9 and 10 (row 11 is bottom border)
  local li0="${lit_lines[0]:-}"
  local li1="${lit_lines[1]:-}"
  local li2="${lit_lines[2]:-}"
  if [[ -n "$li2" ]]; then
    local merged="${li1} ${li2}"
    li1="${merged:0:box_inner-7}..."
  fi
  local l0_plain="  ${li0}"
  local l1_plain="  ${li1}"
  panel_lines+=( "$(_machine_spirit_pad_line "${#l0_plain}" "$box_inner" "  ${c_brass}${li0}${c_rst}" "$c_slate" "$c_rst" "$vbar")" )
  panel_lines+=( "$(_machine_spirit_pad_line "${#l1_plain}" "$box_inner" "  ${c_brass}${li1}${c_rst}" "$c_slate" "$c_rst" "$vbar")" )
  panel_lines+=( "$(printf '%b%s%s%s%b' "$c_slate" "$bl" "$rule" "$br" "$c_rst")" )

  local i
  for (( i = 0; i < 12; i++ )); do
    printf '%b %s\n' "${skull_lines[$i]}" "${panel_lines[$i]}"
  done
}

# Auto-display on interactive TTY login/terminal open unless silenced
if [[ $- == *i* && -t 1 && -n "${TERM:-}" && "${TERM}" != "dumb" && "${MACHINE_SPIRIT_QUIET:-0}" != "1" && "${MACHINE_SPIRIT_ENABLE:-1}" != "0" ]]; then
  machine-spirit
fi
