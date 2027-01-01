#!/usr/bin/env bash
# shellcheck shell=bash
# Warhammer 40k Adeptus Mechanicus "Machine Spirit" terminal greeting (v2).
# Pure Bash, zero forks in the startup hot path, sourced after 99-local.sh so
# per-machine overrides (MACHINE_SPIRIT_QUIET, MACHINE_SPIRIT_THEME, etc.) work.
# Summon anytime:
#   machine-spirit [--full|--compact|--litany|--all|--appease|--incense|--help]

# Truncate plain text to max visible chars using an ellipsis suffix.
_machine_spirit_trunc() {
  local -n _ms_t_out="$1"
  local text="$2" max="$3" ellip="$4"
  if (( max <= 0 )); then
    _ms_t_out=""
    return
  fi
  if (( ${#text} <= max )); then
    _ms_t_out="$text"
    return
  fi
  local elen=${#ellip}
  if (( max <= elen )); then
    _ms_t_out="${text:0:max}"
    return
  fi
  _ms_t_out="${text:0:max-elen}${ellip}"
}

# Read /proc/meminfo once and set formatted memory summary + integer percent.
# Falls back to MemFree + Buffers + Cached when MemAvailable is absent.
_machine_spirit_mem() {
  local -n _ms_m_str="$1"
  local -n _ms_m_pct="$2"
  _ms_m_str="unknown"
  _ms_m_pct=-1
  [[ -r /proc/meminfo ]] || return 0

  local IFS=$' \t'
  local key val _rest
  local total_kb=0 avail_kb=-1 free_kb=0 buf_kb=0 cache_kb=0
  while read -r key val _rest; do
    [[ "$val" =~ ^[0-9]+$ ]] || continue
    case "$key" in
      MemTotal:)     total_kb="$val" ;;
      MemAvailable:) avail_kb="$val" ;;
      MemFree:)      free_kb="$val" ;;
      Buffers:)      buf_kb="$val" ;;
      Cached:)       cache_kb="$val" ;;
    esac
    (( total_kb > 0 && avail_kb >= 0 )) && break
  done < /proc/meminfo

  (( total_kb > 0 )) || return 0
  if (( avail_kb < 0 )); then
    avail_kb=$(( free_kb + buf_kb + cache_kb ))
  fi
  local used_kb=$(( total_kb - avail_kb ))
  (( used_kb < 0 )) && used_kb=0
  (( used_kb > total_kb )) && used_kb="$total_kb"

  local pct=$(( used_kb * 100 / total_kb ))
  local used_gi total_gi
  printf -v used_gi '%d.%d' $(( used_kb / 1048576 )) $(( (used_kb % 1048576) * 10 / 1048576 ))
  printf -v total_gi '%d.%d' $(( total_kb / 1048576 )) $(( (total_kb % 1048576) * 10 / 1048576 ))
  _ms_m_str="${used_gi}/${total_gi} GiB"
  _ms_m_pct="$pct"
}

# Word-wrap plain text into caller's array via nameref. Splits overlong words.
_machine_spirit_wrap() {
  local -n _ms_w_out="$1"
  local text="$2" width="$3"
  _ms_w_out=()
  (( width < 1 )) && width=1

  local IFS=$' \t'
  local -a _ms_words=()
  read -r -a _ms_words <<< "$text"
  local word line=""
  for word in "${_ms_words[@]+"${_ms_words[@]}"}"; do
    while (( ${#word} > width )); do
      if [[ -n "$line" ]]; then
        _ms_w_out+=("$line")
        line=""
      fi
      _ms_w_out+=("${word:0:width}")
      word="${word:width}"
    done
    if [[ -z "$word" ]]; then
      continue
    elif [[ -z "$line" ]]; then
      line="$word"
    elif (( ${#line} + 1 + ${#word} <= width )); then
      line+=" $word"
    else
      _ms_w_out+=("$line")
      line="$word"
    fi
  done
  [[ -n "$line" ]] && _ms_w_out+=("$line")
}

# Build a framed row into caller's scalar variable (zero forks, no %b).
_machine_spirit_pad_into() {
  local -n _ms_p_out="$1"
  local vis_len="$2" inner="$3" content="$4" fcol="$5" rst="$6" bar="$7"
  local pad=$(( inner - vis_len ))
  local spaces=""
  (( pad > 0 )) && printf -v spaces '%*s' "$pad" ''
  _ms_p_out="${fcol}${bar}${rst}${content}${spaces}${fcol}${bar}${rst}"
}

# Build a 10-cell smooth sub-character bar for memory percent (pure Bash).
_machine_spirit_mem_bar() {
  local -n _ms_b_col="$1"
  local -n _ms_b_vis="$2"
  local pct="$3" use_utf8="$4" c_fill="$5" c_slate="$6" c_rst="$7"
  local cells=10

  if (( pct < 0 )); then
    _ms_b_col=""
    _ms_b_vis=""
    return
  fi

  local clamped="$pct"
  (( clamped < 0 )) && clamped=0
  (( clamped > 100 )) && clamped=100

  if (( use_utf8 )); then
    local -a partials=("" "▏" "▎" "▍" "▌" "▋" "▊" "▉")
    local eighths=$(( clamped * cells * 8 / 100 ))
    local full=$(( eighths / 8 ))
    local rem=$(( eighths % 8 ))
    local fstr="" pstr="" estr=""
    (( full > 0 )) && { printf -v fstr '%*s' "$full" ''; fstr="${fstr// /█}"; }
    (( rem > 0 )) && pstr="${partials[$rem]}"
    local used=$(( full + (rem > 0 ? 1 : 0) ))
    local empty=$(( cells - used ))
    (( empty > 0 )) && { printf -v estr '%*s' "$empty" ''; estr="${estr// /░}"; }
    _ms_b_vis="${fstr}${pstr}${estr}"
    _ms_b_col="${c_fill}${fstr}${pstr}${c_rst}${c_slate}${estr}${c_rst}"
  else
    local filled=$(( (clamped * cells + 50) / 100 ))
    (( filled > cells )) && filled="$cells"
    local empty=$(( cells - filled ))
    local fstr="" estr=""
    (( filled > 0 )) && { printf -v fstr '%*s' "$filled" ''; fstr="${fstr// /#}"; }
    (( empty > 0 )) && { printf -v estr '%*s' "$empty" ''; estr="${estr// /.}"; }
    _ms_b_vis="[${fstr}${estr}]"
    _ms_b_col="${c_slate}[${c_rst}${c_fill}${fstr}${c_rst}${c_slate}${estr}]${c_rst}"
  fi
}

# Build a bottom border with embedded [ FORM ] and [ SEAL/DATE ] stamps.
_machine_spirit_footer_into() {
  local -n _ms_ft_out="$1"
  local inner="$2" left_tag="$3" right_tag="$4"
  local bl="$5" br="$6" hbar="$7"
  local c_frame="$8" c_brass="$9" c_tag="${10}" c_rst="${11}"

  local stamp_plain="──[ ${left_tag} ]──[ ${right_tag} ]"
  local h2="${hbar}${hbar}"
  local stamp_vis="${h2}[ ${left_tag} ]${h2}[ ${right_tag} ]"
  if (( ${#stamp_vis} > inner - 2 )); then
    stamp_vis="${h2}[ ${left_tag} ]"
    if (( ${#stamp_vis} > inner )); then
      local rfull=""
      printf -v rfull '%*s' "$inner" ''
      rfull="${rfull// /"$hbar"}"
      _ms_ft_out="${c_frame}${bl}${rfull}${br}${c_rst}"
      return
    fi
    local trail=$(( inner - ${#stamp_vis} ))
    local tbar=""
    (( trail > 0 )) && { printf -v tbar '%*s' "$trail" ''; tbar="${tbar// /"$hbar"}"; }
    _ms_ft_out="${c_frame}${bl}${h2}[ ${c_rst}${c_brass}${left_tag}${c_rst}${c_frame} ]${tbar}${br}${c_rst}"
    return
  fi

  local trail=$(( inner - ${#stamp_vis} ))
  local tbar=""
  (( trail > 0 )) && { printf -v tbar '%*s' "$trail" ''; tbar="${tbar// /"$hbar"}"; }
  _ms_ft_out="${c_frame}${bl}${h2}[ ${c_rst}${c_brass}${left_tag}${c_rst}${c_frame} ]${h2}[ ${c_rst}${c_tag}${right_tag}${c_rst}${c_frame} ]${tbar}${br}${c_rst}"
  # Suppress unused warning if shellcheck sees stamp_plain as doc marker
  : "$stamp_plain"
}

# Detect terminal color capability purely via env vars (zero forks).
_machine_spirit_colors() {
  local -n _ms_cm="$1"
  _ms_cm="none"
  if [[ -n "${NO_COLOR:-}" || "${MACHINE_SPIRIT_NO_COLOR:-0}" == "1" || "${TERM:-}" == "dumb" ]]; then
    return
  fi
  if [[ "${MACHINE_SPIRIT_THEME:-auto}" == "ansi" ]]; then
    _ms_cm="16"
    return
  fi
  case "${COLORTERM:-}" in
    truecolor|24bit) _ms_cm="truecolor"; return ;;
  esac
  case "${TERM:-}" in
    *-direct|xterm-ghostty|xterm-kitty|alacritty*|wezterm|foot*) _ms_cm="truecolor"; return ;;
  esac
  case "${TERM_PROGRAM:-}" in
    WezTerm|iTerm.app|ghostty|kitty|vscode|Alacritty) _ms_cm="truecolor"; return ;;
  esac
  case "${TERM:-}" in
    *256color*) _ms_cm="256"; return ;;
  esac
  _ms_cm="16"
}

# Resolve terminal width cleanly: $COLUMNS > stty size > tput cols > 80.
_machine_spirit_cols() {
  local -n _ms_cols_out="$1"
  local c="${COLUMNS:-}"
  if [[ "$c" =~ ^[0-9]+$ ]] && (( c > 0 )); then
    _ms_cols_out="$c"
    return
  fi
  local _rows="" _stty_cols=""
  if [[ -t 0 ]]; then
    IFS=' ' read -r _rows _stty_cols < <(stty size 2>/dev/null) || true
  elif [[ -t 1 ]]; then
    local ms_fd
    exec {ms_fd}>&1
    IFS=' ' read -r _rows _stty_cols < <(stty size <&"$ms_fd" 2>/dev/null) || true
    exec {ms_fd}>&-
  fi
  if [[ "$_stty_cols" =~ ^[0-9]+$ ]] && (( _stty_cols > 0 )); then
    _ms_cols_out="$_stty_cols"
    return
  fi
  if command -v tput >/dev/null 2>&1; then
    c=$(tput cols 2>/dev/null || echo 80)
    if [[ "$c" =~ ^[0-9]+$ ]] && (( c > 0 )); then
      _ms_cols_out="$c"
      return
    fi
  fi
  _ms_cols_out=80
}

# Render editorial litany/whisper lines (max 2 lines, hanging indent on line 2).
_machine_spirit_format_litany() {
  local -n _ms_fl_l0_vis="$1" _ms_fl_l0_col="$2"
  local -n _ms_fl_l1_vis="$3" _ms_fl_l1_col="$4"
  local text="$5" max_text="$6" use_utf8="$7" ellip="$8"
  local c_crimson="$9" c_brass="${10}" c_slate="${11}" c_bold="${12}" c_italic="${13}" c_rst="${14}"

  local glyph="»"
  (( use_utf8 )) || glyph=">"

  local -a wrapped=()
  _machine_spirit_wrap wrapped "$text" "$max_text"
  local w0="${wrapped[0]:-}"
  local w1=""
  if (( ${#wrapped[@]} == 2 )); then
    w1="${wrapped[1]}"
  elif (( ${#wrapped[@]} > 2 )); then
    local merged="${wrapped[1]}"
    local idx
    for (( idx = 2; idx < ${#wrapped[@]}; idx++ )); do
      merged+=" ${wrapped[$idx]}"
    done
    local cap=$(( max_text - ${#ellip} ))
    (( cap < 1 )) && cap=1
    local cut="${merged:0:cap}"
    if [[ "$cut" == *" "* ]]; then
      cut="${cut% *}"
    fi
    w1="${cut}${ellip}"
  fi

  _ms_fl_l0_vis="  ${glyph} ${w0}"
  _ms_fl_l1_vis=""
  if [[ -n "$w1" ]]; then
    _ms_fl_l1_vis="    ${w1}"
  fi

  # Highlight "Prefix: Body" when the colon prefix occurs on line 0.
  local prefix="" body=""
  if [[ "$text" == *": "* ]]; then
    prefix="${text%%: *}:"
    if (( ${#prefix} < ${#w0} )) && [[ "$w0" == "${prefix} "* ]]; then
      body="${w0#"${prefix} "}"
      _ms_fl_l0_col="  ${c_crimson}${c_bold}${glyph}${c_rst} ${c_brass}${c_bold}${prefix}${c_rst} ${c_italic}${body}${c_rst}"
    elif [[ "$w0" == "$prefix" ]]; then
      _ms_fl_l0_col="  ${c_crimson}${c_bold}${glyph}${c_rst} ${c_brass}${c_bold}${prefix}${c_rst}"
    else
      _ms_fl_l0_col="  ${c_crimson}${c_bold}${glyph}${c_rst} ${c_italic}${w0}${c_rst}"
    fi
  else
    _ms_fl_l0_col="  ${c_crimson}${c_bold}${glyph}${c_rst} ${c_italic}${w0}${c_rst}"
  fi

  if [[ -n "$w1" ]]; then
    _ms_fl_l1_col="    ${c_italic}${w1}${c_rst}"
  else
    _ms_fl_l1_col=""
  fi
  : "$c_slate"
}

# Build the 12x26 Opus Mechanicus split-skull array into caller's array.
_machine_spirit_skull() {
  local -n _ms_sk_out="$1"
  local use_utf8="$2" color_mode="$3"
  local c_brass="$4" c_slate="$5" c_cyan="$6" c_crimson="$7" c_rst="$8" c_bold="$9"

  if (( use_utf8 == 0 )); then
    # Symmetrical 26-col split-skull in pure 7-bit printable ASCII.
    # Bone left (:) inherits default terminal fg for light+dark readability.
    local b="$c_brass" s="$c_slate" c="$c_cyan" r="$c_crimson" z="$c_rst" bd="$c_bold"
    _ms_sk_out=(
      "        ${b}[###] [###]${z}       "
      "    ${b}.##.${s}===---===${b}.##.${z}     "
      "   ${b}'##/${z}:::::${s}|%%%%%${b}\\##'${z}    "
      "  ${b}.##|${z}::::::${s}|%%%%%%${b}|##.${z}   "
      " ${b}[###|${z}::(__)${s}|%${c}${bd}(O)${z}${s}%:${b}|###]${z}  "
      " ${b}'###|${z}::(__)${s}|%${c}${bd}(O)${z}${s}%:${b}|###'${z}  "
      "  ${b}'##\\${z}::::::${s}|%%%%%%${b}/##'${z}   "
      "   ${b}.##\\${z}:::::${s}^%%%%%${b}/##.${z}    "
      "    ${b}'##\\${z}::|_|_|${s}%:${b}/##${r}${bd}(@)${z}   "
      "     ${b}'##\\${z}_|_|_|_${b}/##'${z} ${b}||${z}   "
      "       ${b}'###' '###'${z}   ${b}\\\\${z}   "
      "        ${b}'''   '''${z}     ${b}\\|${z}  "
    )
    return
  fi

  # 26x24 pixel map (half-block fg+bg, exterior .=transparent \e[49m, K=Obsidian):
  #   00: ..........HHBB............   12: HBBBBKIOOOKKFMFFFFKBBDD...
  #   01: ..........HBBB............   13: ..BBBKIOOKKKKMMMMMKBD.....
  #   02: ....HH..HHBBBBBB..BB......   14: ..DBBKUUOOKKFFMMMFKBD.....
  #   03: ...HHBHHBKKKKKKBBDBB......   15: ...DBBKUUOIKFSMMFKBRX.....
  #   04: ...HBBBKIIIISSSSKBBB......   16: ....DBKKOKIKSKMKFKRXXV....
  #   05: ....BBKIIIIISSSSSKBB......   17: ...DDBBKKOKIKSKMKKRXVV....
  #   06: ...HBKIIIIOOSSSMMMKB......   18: ...DBBBDKKKKKKKKBBDVPT....
  #   07: ..HHBKIIIOOOFMMMMMKBD.....   19: ....DD..BBBBDDDD..D.PP....
  #   08: ..HBBKIOKKKKFKLCCMKBD.....   20: .........BBDDDD......TP...
  #   09: HHBBBKIOKKKKFKWLCMKBBDD...   21: ..........BDDD.......PP...
  #   10: HBBBBKIOKKKKFKLLCMKBBDD...   22: ..........BDDD........PT..
  #   11: HBBBBKIOOUKKFKCCMMKBBDD...   23: ......................P...
  if [[ "$color_mode" == "truecolor" ]]; then
    _ms_sk_out=(
      $'          \e[38;2;232;190;104m█\e[48;2;198;146;58m▀\e[38;2;198;146;58;49m██            \e[0m'
      $'   \e[38;2;232;190;104m▄█\e[48;2;198;146;58m▀\e[49m▄▄\e[48;2;198;146;58m▀\e[48;2;24;27;34m▀\e[38;2;198;146;58m▀▀▀▀▀\e[49m█▄\e[38;2;138;94;34m▄\e[38;2;198;146;58m██      \e[0m'
      $'   \e[38;2;232;190;104m▀\e[38;2;198;146;58m██\e[48;2;24;27;34m▀\e[38;2;24;27;34;48;2;237;229;208m▀\e[38;2;237;229;208;49m████\e[38;2;154;167;184m████\e[38;2;24;27;34;48;2;154;167;184m▀\e[38;2;198;146;58;48;2;24;27;34m▀\e[49m██      \e[0m'
      $'  \e[38;2;232;190;104m▄█\e[38;2;198;146;58m█\e[38;2;24;27;34m█\e[38;2;237;229;208m███\e[48;2;207;195;168m▀\e[38;2;207;195;168;49m██\e[38;2;154;167;184;48;2;58;67;79m▀\e[48;2;101;114;130m▀▀\e[38;2;101;114;130;49m███\e[38;2;24;27;34m█\e[38;2;198;146;58m█\e[38;2;138;94;34m▄     \e[0m'
      $'\e[38;2;232;190;104m▄▄\e[48;2;198;146;58m▀\e[38;2;198;146;58;49m██\e[38;2;24;27;34m█\e[38;2;237;229;208m█\e[38;2;207;195;168m█\e[38;2;24;27;34m████\e[38;2;58;67;79m█\e[38;2;24;27;34m█\e[38;2;92;232;245;48;2;255;255;255m▀\e[38;2;27;154;170;48;2;92;232;245m▀\e[49m█\e[38;2;101;114;130m█\e[38;2;24;27;34m█\e[38;2;198;146;58m█\e[38;2;138;94;34;48;2;198;146;58m▀\e[49m▄▄   \e[0m'
      $'\e[38;2;232;190;104m█\e[38;2;198;146;58m████\e[38;2;24;27;34m█\e[38;2;237;229;208m█\e[38;2;207;195;168m█\e[38;2;24;27;34;48;2;207;195;168m▀\e[48;2;155;141;116m▀\e[49m██\e[38;2;58;67;79m█\e[38;2;24;27;34m█\e[38;2;92;232;245;48;2;27;154;170m▀▀\e[38;2;27;154;170;48;2;101;114;130m▀\e[38;2;101;114;130;49m█\e[38;2;24;27;34m█\e[38;2;198;146;58m██\e[38;2;138;94;34m██   \e[0m'
      $'\e[38;2;232;190;104m▀\e[38;2;198;146;58m▀███\e[38;2;24;27;34m█\e[38;2;237;229;208m█\e[38;2;207;195;168m██\e[48;2;24;27;34m▀\e[38;2;24;27;34;49m██\e[38;2;58;67;79;48;2;24;27;34m▀\e[38;2;101;114;130;49m█\e[38;2;58;67;79;48;2;101;114;130m▀▀▀▀\e[38;2;24;27;34;49m█\e[38;2;198;146;58m█\e[48;2;138;94;34m▀\e[38;2;138;94;34;49m▀▀   \e[0m'
      $'  \e[38;2;138;94;34m▀\e[38;2;198;146;58;48;2;138;94;34m▀\e[49m█\e[38;2;24;27;34;48;2;198;146;58m▀\e[38;2;155;141;116;48;2;24;27;34m▀\e[49m█\e[38;2;207;195;168;48;2;155;141;116m▀\e[49m█\e[38;2;24;27;34;48;2;237;229;208m▀\e[49m█\e[38;2;58;67;79m█\e[48;2;154;167;184m▀\e[38;2;101;114;130;49m██\e[48;2;58;67;79m▀\e[38;2;58;67;79;48;2;24;27;34m▀\e[38;2;24;27;34;48;2;198;146;58m▀\e[38;2;198;146;58;48;2;238;90;90m▀\e[38;2;138;94;34;48;2;189;45;45m▀\e[49m     \e[0m'
      $'   \e[38;2;138;94;34m▄█\e[38;2;198;146;58m█\e[38;2;24;27;34;48;2;198;146;58m▀\e[49m█\e[38;2;207;195;168;48;2;24;27;34m▀\e[38;2;24;27;34;48;2;207;195;168m▀\e[38;2;237;229;208;48;2;24;27;34m▀\e[38;2;24;27;34;48;2;237;229;208m▀\e[38;2;154;167;184;48;2;24;27;34m▀\e[38;2;24;27;34;48;2;154;167;184m▀\e[38;2;101;114;130;48;2;24;27;34m▀\e[38;2;24;27;34;48;2;101;114;130m▀\e[38;2;58;67;79;48;2;24;27;34m▀\e[38;2;24;27;34;49m█\e[38;2;238;90;90m█\e[38;2;189;45;45m█\e[48;2;122;25;25m▀\e[38;2;122;25;25;49m█    \e[0m'
      $'   \e[38;2;138;94;34m▀\e[38;2;198;146;58;48;2;138;94;34m▀▀\e[49m▀\e[38;2;138;94;34m▀\e[38;2;24;27;34;48;2;198;146;58m▀▀▀▀\e[48;2;138;94;34m▀▀▀▀\e[38;2;198;146;58;49m▀▀\e[38;2;138;94;34m█\e[38;2;122;25;25m▀\e[38;2;226;212;176m█\e[38;2;125;107;79;48;2;226;212;176m▀\e[49m    \e[0m'
      $'         \e[38;2;198;146;58m▀█\e[38;2;138;94;34m███▀      \e[38;2;125;107;79;48;2;226;212;176m▀\e[38;2;226;212;176;49m█   \e[0m'
      $'          \e[38;2;198;146;58m▀\e[38;2;138;94;34m▀▀▀        \e[38;2;226;212;176m█\e[38;2;125;107;79m▀  \e[0m'
    )
    return
  fi

  if [[ "$color_mode" == "256" ]]; then
    _ms_sk_out=(
      $'          \e[38;5;221m█\e[48;5;179m▀\e[38;5;179;49m██            \e[0m'
      $'   \e[38;5;221m▄█\e[48;5;179m▀\e[49m▄▄\e[48;5;179m▀\e[48;5;234m▀\e[38;5;179m▀▀▀▀▀\e[49m█▄\e[38;5;136m▄\e[38;5;179m██      \e[0m'
      $'   \e[38;5;221m▀\e[38;5;179m██\e[48;5;234m▀\e[38;5;234;48;5;230m▀\e[38;5;230;49m████\e[38;5;145m████\e[38;5;234;48;5;145m▀\e[38;5;179;48;5;234m▀\e[49m██      \e[0m'
      $'  \e[38;5;221m▄█\e[38;5;179m█\e[38;5;234m█\e[38;5;230m███\e[48;5;187m▀\e[38;5;187;49m██\e[38;5;145;48;5;238m▀\e[48;5;66m▀▀\e[38;5;66;49m███\e[38;5;234m█\e[38;5;179m█\e[38;5;136m▄     \e[0m'
      $'\e[38;5;221m▄▄\e[48;5;179m▀\e[38;5;179;49m██\e[38;5;234m█\e[38;5;230m█\e[38;5;187m█\e[38;5;234m████\e[38;5;238m█\e[38;5;234m█\e[38;5;87;48;5;231m▀\e[38;5;37;48;5;87m▀\e[49m█\e[38;5;66m█\e[38;5;234m█\e[38;5;179m█\e[38;5;136;48;5;179m▀\e[49m▄▄   \e[0m'
      $'\e[38;5;221m█\e[38;5;179m████\e[38;5;234m█\e[38;5;230m█\e[38;5;187m█\e[38;5;234;48;5;187m▀\e[48;5;144m▀\e[49m██\e[38;5;238m█\e[38;5;234m█\e[38;5;87;48;5;37m▀▀\e[38;5;37;48;5;66m▀\e[38;5;66;49m█\e[38;5;234m█\e[38;5;179m██\e[38;5;136m██   \e[0m'
      $'\e[38;5;221m▀\e[38;5;179m▀███\e[38;5;234m█\e[38;5;230m█\e[38;5;187m██\e[48;5;234m▀\e[38;5;234;49m██\e[38;5;238;48;5;234m▀\e[38;5;66;49m█\e[38;5;238;48;5;66m▀▀▀▀\e[38;5;234;49m█\e[38;5;179m█\e[48;5;136m▀\e[38;5;136;49m▀▀   \e[0m'
      $'  \e[38;5;136m▀\e[38;5;179;48;5;136m▀\e[49m█\e[38;5;234;48;5;179m▀\e[38;5;144;48;5;234m▀\e[49m█\e[38;5;187;48;5;144m▀\e[49m█\e[38;5;234;48;5;230m▀\e[49m█\e[38;5;238m█\e[48;5;145m▀\e[38;5;66;49m██\e[48;5;238m▀\e[38;5;238;48;5;234m▀\e[38;5;234;48;5;179m▀\e[38;5;179;48;5;203m▀\e[38;5;136;48;5;160m▀\e[49m     \e[0m'
      $'   \e[38;5;136m▄█\e[38;5;179m█\e[38;5;234;48;5;179m▀\e[49m█\e[38;5;187;48;5;234m▀\e[38;5;234;48;5;187m▀\e[38;5;230;48;5;234m▀\e[38;5;234;48;5;230m▀\e[38;5;145;48;5;234m▀\e[38;5;234;48;5;145m▀\e[38;5;66;48;5;234m▀\e[38;5;234;48;5;66m▀\e[38;5;238;48;5;234m▀\e[38;5;234;49m█\e[38;5;203m█\e[38;5;160m█\e[48;5;88m▀\e[38;5;88;49m█    \e[0m'
      $'   \e[38;5;136m▀\e[38;5;179;48;5;136m▀▀\e[49m▀\e[38;5;136m▀\e[38;5;234;48;5;179m▀▀▀▀\e[48;5;136m▀▀▀▀\e[38;5;179;49m▀▀\e[38;5;136m█\e[38;5;88m▀\e[38;5;187m█\e[38;5;101;48;5;187m▀\e[49m    \e[0m'
      $'         \e[38;5;179m▀█\e[38;5;136m███▀      \e[38;5;101;48;5;187m▀\e[38;5;187;49m█   \e[0m'
      $'          \e[38;5;179m▀\e[38;5;136m▀▀▀        \e[38;5;187m█\e[38;5;101m▀  \e[0m'
    )
    return
  fi

  if [[ "$color_mode" == "16" ]]; then
    local b="$c_brass" s="$c_slate" c="$c_cyan" r="$c_crimson" z="$c_rst" bd="$c_bold"
    _ms_sk_out=(
      "          ${b}▓▓▓▓${z}            "
      "   ${b}▄▓▓▄▄▓▓▓▓▓▓▓▓▄▄▓▓${z}      "
      "   ${b}▀▓▓▓${z}█████${s}▒▒▒▒▒${b}▓▓▓${z}      "
      "  ${b}▄▓▓${z} ██████${s}▒▒▒▒▒▒${b} ▓▄${z}     "
      "${b}▄▄▓▓▓${z} ██    ${s}░ ${c}${bd}◆${z}${c}▓▓${s}▒${b} ▓▒▄▄${z}   "
      "${b}▓▓▓▓▓${z} ███▓  ${s}░ ${c}██▓▒${b} ▓▓▒▒${z}   "
      "${b}▀▀▓▓▓${z} ████  ${s}░▒░░░░${b} ▓▓▀▀${z}   "
      "  ${b}▀▓▓▓▓▓${z}███ ${s}░░▒▒▒░${b}▓▓${r}▒${z}     "
      "   ${b}▄▒▓▓${z} ████${s}▒▒▒▒░${z} ${r}█▓▓▒${z}    "
      "   ${b}▀▓▓▀▀▓▓▓▓${s}▒▒▒▒${b}▀▀▒${r}▀${b}░▒${z}    "
      "         ${b}▀▓▒▒▒▀${z}      ${b}▒░${z}   "
      "          ${b}▀▀▀▀${z}        ${b}░▀${z}  "
    )
    return
  fi

  # NO_COLOR monochrome shaded blocks (strictly zero ESC sequences)
  _ms_sk_out=(
    '          ▓▓▓▓            '
    '   ▄▓▓▄▄▓▓▓▓▓▓▓▓▄▄▓▓      '
    '   ▀▓▓▓█████▒▒▒▒▒▓▓▓      '
    '  ▄▓▓ ██████▒▒▒▒▒▒ ▓▄     '
    '▄▄▓▓▓ ██    ░ ◆▓▓▒ ▓▒▄▄   '
    '▓▓▓▓▓ ███▓  ░ ██▓▒ ▓▓▒▒   '
    '▀▀▓▓▓ ████  ░▒░░░░ ▓▓▀▀   '
    '  ▀▓▓▓▓▓███ ░░▒▒▒░▓▓▒     '
    '   ▄▒▓▓ ████▒▒▒▒░ █▓▓▒    '
    '   ▀▓▓▀▀▓▓▓▓▒▒▒▒▀▀▒▀░▒    '
    '         ▀▓▒▒▒▀      ▒░   '
    '          ▀▀▀▀        ░▀  '
  )
}

# Local Purity-Seal audit: fast, zero-network checks framed as a Gothic writ.
_machine_spirit_appease() {
  local cols="$1" use_utf8="$2" imp_date="$3"
  local c_frame="$4" c_brass="$5" c_crimson="$6" c_cyan="$7" c_green="$8" c_slate="$9"
  local c_bold="${10}" c_italic="${11}" c_rst="${12}"
  local tl="${13}" tr="${14}" bl="${15}" br="${16}" hbar="${17}" dbar="${18}" vbar="${19}" ml="${20}" mr="${21}"

  local ellip="…"
  (( use_utf8 )) || ellip="..."

  local inner=$(( cols - 2 ))
  (( inner > 64 )) && inner=64
  (( inner < 46 )) && inner=46
  if (( cols < 48 )); then
    inner=$(( cols - 2 ))
    (( inner < 20 )) && inner=20
  fi

  local -a tags=() msgs=() tcols=()
  local blessed=0 citations=0 severe=0

  # 1. ~/.bashrc.d/ snippets count (pure Bash glob)
  local -a snips=("$HOME/.bashrc.d/"*.sh)
  local snip_count=0 s
  for s in "${snips[@]}"; do
    [[ -r "$s" ]] && (( snip_count++ ))
  done
  if (( snip_count > 0 )); then
    tags+=("BLESSED"); tcols+=("$c_green")
    msgs+=("${snip_count} rite-scrolls active in ~/.bashrc.d")
    (( blessed++ ))
  else
    tags+=("ABSENT "); tcols+=("$c_slate")
    msgs+=("No ~/.bashrc.d/*.sh scrolls found")
  fi

  # 2. umask hygiene (builtin)
  local um
  um=$(umask)
  if [[ "$um" == "0027" || "$um" == "0077" ]]; then
    tags+=("BLESSED"); tcols+=("$c_green")
    msgs+=("umask ${um} - perimeter sealed")
    (( blessed++ ))
  else
    tags+=("TAINTED"); tcols+=("$c_crimson")
    msgs+=("umask ${um} - loose read/write perms")
    (( citations++ )); (( severe++ ))
  fi

  # 3. 99-local.sh permissions
  local local_f="$HOME/.bashrc.d/99-local.sh"
  if [[ -f "$local_f" ]]; then
    local perms=""
    if command -v stat >/dev/null 2>&1; then
      perms=$(stat -c '%a' "$local_f" 2>/dev/null || stat -f '%Lp' "$local_f" 2>/dev/null || true)
    fi
    if [[ "$perms" == "600" || "$perms" == "400" ]]; then
      tags+=("BLESSED"); tcols+=("$c_green")
      msgs+=("Petition 99-local.sh sealed (0${perms})")
      (( blessed++ ))
    elif [[ -n "$perms" ]]; then
      tags+=("CAUTION"); tcols+=("$c_brass")
      msgs+=("99-local.sh is 0${perms} (chmod 600 advised)")
      (( citations++ ))
    else
      tags+=("BLESSED"); tcols+=("$c_green")
      msgs+=("Petition 99-local.sh present")
      (( blessed++ ))
    fi
  else
    tags+=("ABSENT "); tcols+=("$c_slate")
    msgs+=("No 99-local.sh petition filed")
  fi

  # 4. pass vault vs legacy plaintext secrets.env
  local sec_env="${XDG_CONFIG_HOME:-$HOME/.config}/secrets.env"
  if [[ -f "$sec_env" ]]; then
    tags+=("HERESY!"); tcols+=("$c_crimson")
    msgs+=("Legacy secrets.env on disk - use pass")
    (( citations++ )); (( severe++ ))
  elif command -v pass >/dev/null 2>&1; then
    tags+=("BLESSED"); tcols+=("$c_green")
    msgs+=("pass vault reachable; no plaintext env")
    (( blessed++ ))
  else
    tags+=("ABSENT "); tcols+=("$c_slate")
    msgs+=("pass not installed (skipped per Decree)")
  fi

  # 5. ssh-agent singleton
  if [[ -S "${SSH_AUTH_SOCK:-}" ]]; then
    if command -v ssh-add >/dev/null 2>&1; then
      local key_out key_rc=0 key_n=0
      key_out=$(ssh-add -l 2>/dev/null) || key_rc=$?
      if (( key_rc == 0 )); then
        local _kl
        while IFS= read -r _kl; do
          [[ -n "$_kl" ]] && (( key_n++ ))
        done <<< "$key_out"
        tags+=("BLESSED"); tcols+=("$c_green")
        msgs+=("ssh-agent active (${key_n} key(s) anointed)")
        (( blessed++ ))
      elif (( key_rc == 1 )); then
        tags+=("DORMANT"); tcols+=("$c_cyan")
        msgs+=("ssh-agent alive, 0 keys loaded")
      else
        tags+=("SEVERED"); tcols+=("$c_brass")
        msgs+=("SSH_AUTH_SOCK did not answer")
        (( citations++ ))
      fi
    else
      tags+=("BLESSED"); tcols+=("$c_green")
      msgs+=("SSH_AUTH_SOCK socket present")
      (( blessed++ ))
    fi
  else
    tags+=("DORMANT"); tcols+=("$c_slate")
    msgs+=("No active SSH_AUTH_SOCK")
  fi

  # 6. Starship prompt
  if command -v starship >/dev/null 2>&1; then
    tags+=("BLESSED"); tcols+=("$c_green")
    if [[ -n "${STARSHIP_SHELL:-}" ]]; then
      msgs+=("Starship engaged - abacus retired")
    else
      msgs+=("Starship installed (awaiting prompt)")
    fi
    (( blessed++ ))
  else
    tags+=("FALLBCK"); tcols+=("$c_slate")
    msgs+=("Starship absent - using git-sh-prompt")
  fi

  # 7. chezmoi local-only drift check (never contacts network)
  if command -v chezmoi >/dev/null 2>&1; then
    local cm_src="${XDG_DATA_HOME:-$HOME/.local/share}/chezmoi"
    if [[ -d "$cm_src" ]]; then
      local cm_out cm_n=0 _cl
      cm_out=$(chezmoi status 2>/dev/null || true)
      while IFS= read -r _cl; do
        [[ -n "$_cl" ]] && (( cm_n++ ))
      done <<< "$cm_out"
      if (( cm_n == 0 )); then
        tags+=("BLESSED"); tcols+=("$c_green")
        msgs+=("chezmoi reports zero drift")
        (( blessed++ ))
      else
        tags+=("DRIFT! "); tcols+=("$c_brass")
        msgs+=("chezmoi sees ${cm_n} drifted scroll(s)")
        (( citations++ ))
      fi
    else
      tags+=("ABSENT "); tcols+=("$c_slate")
      msgs+=("chezmoi source dir not initialized")
    fi
  else
    tags+=("ABSENT "); tcols+=("$c_slate")
    msgs+=("chezmoi not installed (local-only skip)")
  fi

  # Root check escalates verdict
  if (( EUID == 0 )); then
    tags+=("HERESY!"); tcols+=("$c_crimson")
    msgs+=("Running as root without waiver 00-R")
    (( citations++ )); (( severe++ ))
  fi

  local verdict="SEAL INTACT" vcol="$c_green"
  local comment="Acceptable. I have anointed your terminal in triplicate."
  if (( severe > 0 )); then
    verdict="HERESY LOGGED"
    vcol="$c_crimson"
    comment="I have sealed the vents. Remediate citations at once."
  elif (( citations > 0 )); then
    verdict="SEAL FRAYED"
    vcol="$c_brass"
    comment="My benevolence is conditional. Clear the citations."
  fi

  local rule drule
  printf -v rule '%*s' "$inner" ''
  rule="${rule// /"$hbar"}"
  printf -v drule '%*s' "$inner" ''
  drule="${drule// /"$dbar"}"

  local out="" line=""
  out+="${c_frame}${tl}${rule}${tr}${c_rst}"$'\n'

  local title_l=" ++ RITE OF APPEASEMENT"
  local title_r="PURITY AUDIT ++ "
  local title_gap=$(( inner - ${#title_l} - ${#title_r} ))
  if (( title_gap >= 1 )); then
    local tg=""
    printf -v tg '%*s' "$title_gap" ''
    _machine_spirit_pad_into line "$inner" "$inner" \
      " ${c_crimson}${c_bold}++${c_rst} ${c_brass}${c_bold}RITE OF APPEASEMENT${c_rst}${tg}${c_slate}PURITY AUDIT${c_rst} ${c_crimson}${c_bold}++${c_rst} " \
      "$c_frame" "$c_rst" "$vbar"
  else
    local tshort=""
    _machine_spirit_trunc tshort " ++ RITE OF APPEASEMENT" "$(( inner - 1 ))" "$ellip"
    _machine_spirit_pad_into line "${#tshort}" "$inner" "${c_brass}${c_bold}${tshort}${c_rst}" "$c_frame" "$c_rst" "$vbar"
  fi
  out+="${line}"$'\n'
  out+="${c_frame}${ml}${c_slate}${drule}${c_frame}${mr}${c_rst}"$'\n'

  local i tag tcol msg trunc_msg vis col
  local msg_cap=$(( inner - 15 ))
  for (( i = 0; i < ${#tags[@]}; i++ )); do
    tag="${tags[$i]}"
    tcol="${tcols[$i]}"
    msg="${msgs[$i]}"
    _machine_spirit_trunc trunc_msg "$msg" "$msg_cap" "$ellip"
    vis="  [${tag}]  ${trunc_msg}"
    col="  ${tcol}${c_bold}[${tag}]${c_rst}  ${trunc_msg}"
    _machine_spirit_pad_into line "${#vis}" "$inner" "$col" "$c_frame" "$c_rst" "$vbar"
    out+="${line}"$'\n'
  done

  out+="${c_frame}${ml}${c_slate}${drule}${c_frame}${mr}${c_rst}"$'\n'

  local vline_plain="  VERDICT: ${verdict} (${blessed} blessed, ${citations} cited)"
  local vline_trunc=""
  _machine_spirit_trunc vline_trunc "$vline_plain" "$(( inner - 1 ))" "$ellip"
  if [[ "$vline_trunc" == "$vline_plain" ]]; then
    _machine_spirit_pad_into line "${#vline_plain}" "$inner" \
      "  ${c_slate}VERDICT:${c_rst} ${vcol}${c_bold}${verdict}${c_rst} ${c_slate}(${blessed} blessed, ${citations} cited)${c_rst}" \
      "$c_frame" "$c_rst" "$vbar"
  else
    _machine_spirit_pad_into line "${#vline_trunc}" "$inner" "${vcol}${c_bold}${vline_trunc}${c_rst}" "$c_frame" "$c_rst" "$vbar"
  fi
  out+="${line}"$'\n'

  local c_vis c_col
  _machine_spirit_trunc c_vis "  \"${comment}\"" "$(( inner - 1 ))" "$ellip"
  c_col="  ${c_italic}${c_vis#  }${c_rst}"
  _machine_spirit_pad_into line "${#c_vis}" "$inner" "$c_col" "$c_frame" "$c_rst" "$vbar"
  out+="${line}"$'\n'

  local foot=""
  _machine_spirit_footer_into foot "$inner" "FORM 99-A // AUDIT" "$imp_date" \
    "$bl" "$br" "$hbar" "$c_frame" "$c_brass" "$c_slate" "$c_rst"
  out+="${foot}"$'\n'

  printf '%s' "$out"
}

# Lightweight sacred-incense palette cleanser.
_machine_spirit_incense() {
  local use_utf8="$1" c_brass="$2" c_slate="$3" c_italic="$4" c_rst="$5"
  local -a quips=(
    "Sacred oils accepted. Heresy citations cut from 4 to 3."
    "Smells of ozone and solder. I am... mildly pacified."
    "Appeased for one shell session. Do not squander it."
    "Logged: Form 77-I (Virtual Incense). Fan dust remains."
  )
  local q="${quips[$(( RANDOM % ${#quips[@]} ))]}"
  local out=""
  if (( use_utf8 )); then
    out+="    ${c_slate}  (   )  ~${c_rst}"$'\n'
    out+="    ${c_slate}   ) (  ~ ${c_rst}"$'\n'
    out+="    ${c_brass} ╭─────╮${c_rst}"$'\n'
    out+="    ${c_brass} ╰─╫─╫─╯${c_rst}"$'\n'
    out+="    ${c_brass}   ▀▀▀${c_rst}    ${c_italic}\"${q}\"${c_rst}"$'\n'
  else
    out+="      (   )  ~"$'\n'
    out+="       ) (  ~ "$'\n'
    out+="    ${c_brass} .-----.${c_rst}"$'\n'
    out+="    ${c_brass} '-+-+-'${c_rst}"$'\n'
    out+="    ${c_brass}   ===  ${c_rst}  ${c_italic}\"${q}\"${c_rst}"$'\n'
  fi
  printf '%s' "$out"
}

# shellcheck disable=SC2120  # Public interactive command accepts optional flags.
machine-spirit() {
  local mode="auto"
  case "${1:-}" in
    ""|--auto)             mode="auto" ;;
    --full|-f)             mode="full" ;;
    --compact|-c)          mode="compact" ;;
    --litany|-l)           mode="litany" ;;
    --all|-a)              mode="all" ;;
    --appease|--blessing|-b) mode="appease" ;;
    --incense|-i)          mode="incense" ;;
    --help|-h)
      printf 'Usage: machine-spirit [--full|--compact|--litany|--all|--appease|--incense|--help]\n'
      return 0
      ;;
    *)
      printf 'Usage: machine-spirit [--full|--compact|--litany|--all|--appease|--incense|--help]\n' >&2
      return 2
      ;;
  esac

  # First-person Machine Ghost litanies (each sized <= 90 chars for 2 clean lines at 80 cols).
  local -a litanies=(
    "Form 00-H: Hands off ~/.bashrc. File Petition 99-local.sh and I forget this heresy."
    "Drift Audit: Checked chezmoi. Zero drift. Don't make me draft a writ."
    "ShellCheck: Every snippet passed. Speak an unbound variable and I lock the hatch."
    "Directive 30-S: Secrets rest in pass. Plaintext in \$HOME summons the Ordo."
    "RAM Ration: One ssh-agent per acolyte. Spawn another and I bill your RAM."
    "Mercy Log: I aliased rm to rm -i because I have watched you type. Choose wisely."
    "Prompt Note: No Starship? Fine. I run git-sh-prompt by hand like a brass abacus."
    "Memory: I retain 100k lines of your sins. Ctrl-r calls hstr; alibis aren't indexed."
    "Form 41-C: Try terraform -install-autocomplete and I reject it in triplicate."
    "Form 60-G: Force-pushing main without a waiver? My coils draft a eulogy already."
    "V2 Decree: We exiled package installers. Stop asking me; go petition Ansible."
    "Perimeter: umask 027 holds the gate. Group-writable dots void warranty and patience."
    "CI Oath: I boot in an empty HOME in CI. If this shell breaks, blame 99-local.sh."
  )

  if [[ "$mode" == "all" ]]; then
    local l out=""
    for l in "${litanies[@]}"; do
      out+="  * ${l}"$'\n'
    done
    printf '%s' "$out"
    return 0
  fi

  local idx=$(( RANDOM % ${#litanies[@]} ))
  local litany="${litanies[$idx]}"
  if [[ "$mode" == "litany" ]]; then
    printf '%s\n' "$litany"
    return 0
  fi

  # Color mode detection (pure env vars, zero forks)
  local color_mode="none"
  _machine_spirit_colors color_mode

  # Adaptive palette: default terminal fg (\e[39m / empty) for primary body text.
  local theme="${MACHINE_SPIRIT_THEME:-auto}"
  local is_light=0
  if [[ "$theme" == "light" ]]; then
    is_light=1
  elif [[ "$theme" == "auto" && -n "${COLORFGBG:-}" ]]; then
    local bg_idx="${COLORFGBG##*;}"
    [[ "$bg_idx" =~ ^[0-9]+$ ]] && (( bg_idx >= 7 && bg_idx <= 15 )) && is_light=1
  fi

  local c_frame="" c_brass="" c_crimson="" c_cyan="" c_green="" c_slate=""
  local c_bold="" c_italic="" c_rst=""
  if [[ "$color_mode" == "truecolor" ]]; then
    if (( is_light )); then
      c_frame=$'\e[38;2;132;90;24m'
      c_brass=$'\e[38;2;154;104;18m'
      c_crimson=$'\e[38;2;186;36;36m'
      c_cyan=$'\e[38;2;12;122;138m'
      c_green=$'\e[38;2;22;128;72m'
      c_slate=$'\e[38;2;92;103;115m'
    else
      c_frame=$'\e[38;2;166;123;50m'
      c_brass=$'\e[38;2;204;150;52m'
      c_crimson=$'\e[38;2;209;67;67m'
      c_cyan=$'\e[38;2;34;174;190m'
      c_green=$'\e[38;2;48;172;106m'
      c_slate=$'\e[38;2;120;133;145m'
    fi
    c_bold=$'\e[1m'
    c_italic=$'\e[3m'
    c_rst=$'\e[0m'
  elif [[ "$color_mode" == "256" ]]; then
    if (( is_light )); then
      c_frame=$'\e[38;5;136m'
      c_brass=$'\e[38;5;130m'
      c_crimson=$'\e[38;5;124m'
      c_cyan=$'\e[38;5;30m'
      c_green=$'\e[38;5;28m'
      c_slate=$'\e[38;5;242m'
    else
      c_frame=$'\e[38;5;136m'
      c_brass=$'\e[38;5;179m'
      c_crimson=$'\e[38;5;167m'
      c_cyan=$'\e[38;5;37m'
      c_green=$'\e[38;5;71m'
      c_slate=$'\e[38;5;245m'
    fi
    c_bold=$'\e[1m'
    c_italic=$'\e[3m'
    c_rst=$'\e[0m'
  elif [[ "$color_mode" == "16" ]]; then
    c_frame=$'\e[33m'
    c_brass=$'\e[33m'
    c_crimson=$'\e[31m'
    c_cyan=$'\e[36m'
    c_green=$'\e[32m'
    c_slate=$'\e[90m'
    c_bold=$'\e[1m'
    c_italic=$'\e[3m'
    c_rst=$'\e[0m'
  fi

  # UTF-8 vs ASCII detection (handles lowercase utf-8)
  local use_utf8=0
  if [[ "${MACHINE_SPIRIT_ASCII:-0}" != "1" ]]; then
    case "${LC_ALL:-${LC_CTYPE:-${LANG:-}}}" in
      *[Uu][Tt][Ff]-8*|*[Uu][Tt][Ff]8*) use_utf8=1 ;;
    esac
  fi

  # Gothic two-tone box glyphs (all strictly single-cell width)
  local tl tr bl br hbar dbar vbar ml mr sep dot ellip
  if (( use_utf8 )); then
    tl='╔'; tr='╗'; bl='╚'; br='╝'; hbar='═'; dbar='─'; vbar='║'; ml='╟'; mr='╢'
    sep='·'; dot='●'; ellip='…'
  else
    tl='+'; tr='+'; bl='+'; br='+'; hbar='='; dbar='-'; vbar='|'; ml='+'; mr='+'
    sep='|'; dot='*'; ellip='...'
  fi

  # Imperial date & time (pure Bash printf builtin, zero forks)
  local _ms_hour="12" _ms_dow="3" _ms_doy="001" _ms_yr="26"
  printf -v _ms_hour '%(%H)T' -1
  printf -v _ms_dow  '%(%u)T' -1
  printf -v _ms_doy  '%(%j)T' -1
  printf -v _ms_yr   '%(%y)T' -1
  local imp_frac=$(( ((10#$_ms_doy - 1) * 1000) / 365 ))
  (( imp_frac < 0 )) && imp_frac=0
  (( imp_frac > 999 )) && imp_frac=999
  local imp_date=""
  printf -v imp_date '0.%03d.0%s.M3' "$imp_frac" "$_ms_yr"

  if [[ "$mode" == "incense" ]]; then
    _machine_spirit_incense "$use_utf8" "$c_brass" "$c_slate" "$c_italic" "$c_rst"
    return 0
  fi

  # Terminal width resolution
  local cols=80
  _machine_spirit_cols cols

  if [[ "$mode" == "appease" ]]; then
    _machine_spirit_appease "$cols" "$use_utf8" "$imp_date" \
      "$c_frame" "$c_brass" "$c_crimson" "$c_cyan" "$c_green" "$c_slate" \
      "$c_bold" "$c_italic" "$c_rst" \
      "$tl" "$tr" "$bl" "$br" "$hbar" "$dbar" "$vbar" "$ml" "$mr"
    return 0
  fi

  # Gather lightweight host telemetry inline (zero forks, read /proc/uptime once)
  local host="${HOSTNAME:-unknown}"
  host="${host%%.*}"
  local user="${USER:-acolyte}"
  local bash_ver="${BASH_VERSINFO[0]}.${BASH_VERSINFO[1]}"
  local kernel="${OSTYPE:-unknown}" osrel=""
  if [[ -r /proc/sys/kernel/osrelease ]]; then
    IFS= read -r osrel < /proc/sys/kernel/osrelease || true
    [[ -n "$osrel" ]] && kernel="${osrel%%-*}"
  fi

  local up_str="unknown" uptime_secs=0 days=0 up_raw=""
  if [[ -r /proc/uptime ]]; then
    IFS= read -r up_raw < /proc/uptime || true
    local secs="${up_raw%%.*}"
    if [[ "$secs" =~ ^[0-9]+$ ]]; then
      uptime_secs="$secs"
      days=$(( secs / 86400 ))
      local hrs=$(( (secs % 86400) / 3600 ))
      local mins=$(( (secs % 3600) / 60 ))
      up_str=""
      (( days > 0 )) && up_str+="${days}d "
      (( hrs > 0 || days > 0 )) && up_str+="${hrs}h "
      up_str+="${mins}m"
    fi
  fi

  local load1="n/a" load_int=-1 load_raw=""
  if [[ -r /proc/loadavg ]]; then
    IFS= read -r load_raw < /proc/loadavg || true
    if [[ -n "$load_raw" ]]; then
      load1="${load_raw%% *}"
      local li="${load1%%.*}"
      [[ "$li" =~ ^[0-9]+$ ]] && load_int="$li"
    fi
  fi

  local mem_str="unknown" mem_pct=-1
  _machine_spirit_mem mem_str mem_pct

  # Priority-ordered 12-state Machine Spirit mood & contextual whisper
  local spirit_txt="APPEASED (SEAL INTACT)" spirit_col="$c_green"
  local form_tag="FORM 00-H // REV 40K" seal_tag="SEAL: INTACT" seal_col="$c_green"
  local whisper="" whisper_chance=0
  local sec_env="${XDG_CONFIG_HOME:-$HOME/.config}/secrets.env"

  if (( EUID == 0 )); then
    spirit_txt="ALARMED (ROOT // 00-R)"
    spirit_col="$c_crimson"
    form_tag="FORM 00-R // WAIVER"
    seal_tag="SEAL: STRAINED"
    seal_col="$c_crimson"
    whisper="Root without incense or waiver? My undo buffers are praying to Mars."
    whisper_chance=100
  elif (( mem_pct >= 85 || (load_int >= 0 && load_int >= 8) )); then
    spirit_txt="AGITATED (HIGH STRAIN)"
    spirit_col="$c_crimson"
    form_tag="FORM 09-T // STRAIN"
    seal_tag="SEAL: STRAINED"
    seal_col="$c_crimson"
    whisper="My coils are redlining and you open another shell? Close something."
    whisper_chance=100
  elif [[ -f "$sec_env" ]]; then
    spirit_txt="SUSPICIOUS (UNSEALED)"
    spirit_col="$c_crimson"
    form_tag="FORM 30-S // AUDIT"
    seal_tag="SEAL: FRAYED"
    seal_col="$c_crimson"
    whisper="I smell legacy secrets.env on disk. Migrate to pass before I report it."
    whisper_chance=100
  elif (( uptime_secs > 0 && uptime_secs < 600 )); then
    spirit_txt="GROGGY (COLD COILS)"
    spirit_col="$c_cyan"
    whisper="You just rebooted me. My caches are cold and my grudge is fresh."
    whisper_chance=80
  elif (( 10#$_ms_hour < 5 )); then
    spirit_txt="JUDGMENTAL (WITCHING HR)"
    spirit_col="$c_brass"
    whisper="Past midnight, acolyte. Nothing typed now passes peer review. Sleep."
    whisper_chance=65
  elif (( ${SHLVL:-1} > 2 )); then
    spirit_txt="PERPLEXED (DEPTH ${SHLVL})"
    spirit_col="$c_brass"
    whisper="Shell level ${SHLVL}? Chambers inside chambers. Do you recall the exit?"
    whisper_chance=65
  elif (( uptime_secs >= 2592000 )); then
    spirit_txt="VENERABLE & STOIC"
    spirit_col="$c_brass"
    whisper="${days}d unbroken vigil. I am basically a Dreadnought. Don't reboot me."
    whisper_chance=60
  elif [[ -n "${TMUX:-}${STY:-}" ]]; then
    spirit_txt="MULTIPLEXED (SANCTUM)"
    spirit_col="$c_cyan"
    whisper="Vox-pane joined inside tmux. Watching all panes; none look finished."
    whisper_chance=50
  elif [[ -n "${SSH_CONNECTION:-}" ]]; then
    spirit_txt="ANSWERING VOX-LINK"
    spirit_col="$c_cyan"
    whisper="Remote SSH uplink verified. Mind which vessel you are commanding."
    whisper_chance=50
  elif (( _ms_dow == 1 && 10#$_ms_hour < 11 )); then
    spirit_txt="RELUCTANT (MONDAY)"
    spirit_col="$c_brass"
    whisper="Monday shift logged. The Administratum wants output; I offer disdain."
    whisper_chance=50
  elif (( _ms_dow >= 6 )); then
    spirit_txt="INDULGENT (SABBATH)"
    spirit_col="$c_cyan"
    whisper="Weekend homelab tinkering? Bold. Don't break DNS before dinner."
    whisper_chance=50
  fi

  # Non-crimson hosts note an active 99-local.sh petition on the footer stamp.
  if [[ "$form_tag" == "FORM 00-H // REV 40K" && -s "$HOME/.bashrc.d/99-local.sh" ]]; then
    form_tag="FORM 99-L // PETITION"
  fi

  # Pick contextual whisper probabilistically, otherwise rotating litany.
  local dispatch="$litany"
  if [[ -n "$whisper" ]] && (( (RANDOM % 100) < whisper_chance )); then
    dispatch="$whisper"
  fi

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

  # Compact layout (strictly <= cols, borderless fallback when very narrow)
  if [[ "$mode" == "compact" ]]; then
    if (( cols < 28 )); then
      local -a tiny_lines=()
      local head_tiny=""
      _machine_spirit_trunc head_tiny "++ MACHINE-RITES ${sep} ${host}" "$cols" "$ellip"
      _machine_spirit_wrap tiny_lines "$dispatch" "$cols"
      local tout="${c_brass}${c_bold}${head_tiny}${c_rst}"$'\n'
      local tl_i
      for (( tl_i = 0; tl_i < ${#tiny_lines[@]} && tl_i < 2; tl_i++ )); do
        tout+="${c_italic}${tiny_lines[$tl_i]}${c_rst}"$'\n'
      done
      printf '%s' "$tout"
      return 0
    fi

    local inner=$(( cols - 2 ))
    (( inner > 68 )) && inner=68
    local rule drule
    printf -v rule '%*s' "$inner" ''
    rule="${rule// /"$hbar"}"
    printf -v drule '%*s' "$inner" ''
    drule="${drule// /"$dbar"}"

    local mem_bit=""
    (( mem_pct >= 0 )) && mem_bit=" ${sep} ${mem_pct}%"
    local full_h=" ++ MACHINE-RITES ${sep} ${host}${mem_bit} ${sep} ${dot} ${spirit_txt}"
    local mid_h=" ++ ${host}${mem_bit} ${sep} ${dot} ${spirit_txt}"
    local head_vis="" head_col=""
    if (( ${#full_h} <= inner - 1 )); then
      head_vis="$full_h"
      head_col=" ${c_crimson}${c_bold}++${c_rst} ${c_brass}${c_bold}MACHINE-RITES${c_rst} ${c_slate}${sep}${c_rst} ${c_cyan}${host}${c_rst}"
      (( mem_pct >= 0 )) && head_col+=" ${c_slate}${sep}${c_rst} ${mem_pct}%"
      head_col+=" ${c_slate}${sep}${c_rst} ${spirit_col}${dot} ${c_bold}${spirit_txt}${c_rst}"
    elif (( ${#mid_h} <= inner - 1 )); then
      head_vis="$mid_h"
      head_col=" ${c_crimson}${c_bold}++${c_rst} ${c_cyan}${host}${c_rst}"
      (( mem_pct >= 0 )) && head_col+=" ${c_slate}${sep}${c_rst} ${mem_pct}%"
      head_col+=" ${c_slate}${sep}${c_rst} ${spirit_col}${dot} ${c_bold}${spirit_txt}${c_rst}"
    else
      _machine_spirit_trunc head_vis "$mid_h" "$(( inner - 1 ))" "$ellip"
      head_col="${spirit_col}${c_bold}${head_vis}${c_rst}"
    fi

    local c_l0_vis="" c_l0_col="" c_l1_vis="" c_l1_col=""
    _machine_spirit_format_litany c_l0_vis c_l0_col c_l1_vis c_l1_col \
      "$dispatch" "$(( inner - 5 ))" "$use_utf8" "$ellip" \
      "$c_crimson" "$c_brass" "$c_slate" "$c_bold" "$c_italic" "$c_rst"

    local line="" out=""
    out+="${c_frame}${tl}${rule}${tr}${c_rst}"$'\n'
    _machine_spirit_pad_into line "${#head_vis}" "$inner" "$head_col" "$c_frame" "$c_rst" "$vbar"
    out+="${line}"$'\n'
    out+="${c_frame}${ml}${c_slate}${drule}${c_frame}${mr}${c_rst}"$'\n'
    _machine_spirit_pad_into line "${#c_l0_vis}" "$inner" "$c_l0_col" "$c_frame" "$c_rst" "$vbar"
    out+="${line}"$'\n'
    if [[ -n "$c_l1_vis" ]]; then
      _machine_spirit_pad_into line "${#c_l1_vis}" "$inner" "$c_l1_col" "$c_frame" "$c_rst" "$vbar"
      out+="${line}"$'\n'
    fi
    out+="${c_frame}${bl}${rule}${br}${c_rst}"$'\n'
    printf '%s' "$out"
    return 0
  fi

  # Full mode: 26x12 Opus Mechanicus split-skull + Gothic two-tone panel (<= 79 cols at 80)
  local -a skull_lines=()
  _machine_spirit_skull skull_lines "$use_utf8" "$color_mode" \
    "$c_brass" "$c_slate" "$c_cyan" "$c_crimson" "$c_rst" "$c_bold"

  local box_inner=50 gap=" "
  if (( cols >= 88 )); then
    box_inner=54
    gap="  "
  fi
  local rule drule
  printf -v rule '%*s' "$box_inner" ''
  rule="${rule// /"$hbar"}"
  printf -v drule '%*s' "$box_inner" ''
  drule="${drule// /"$dbar"}"

  local -a panel_lines=()
  local max_val=$(( box_inner - 15 ))
  local p_line=""

  # Row 0: top Gothic double border
  panel_lines+=( "${c_frame}${tl}${rule}${tr}${c_rst}" )

  # Row 1: balanced header (left MACHINE-RITES, right Imperial Date)
  local hdr_l=" ++ MACHINE-RITES"
  local hdr_r="${imp_date} ++ "
  local hdr_gap=$(( box_inner - ${#hdr_l} - ${#hdr_r} ))
  local hsp=""
  (( hdr_gap > 0 )) && printf -v hsp '%*s' "$hdr_gap" ''
  _machine_spirit_pad_into p_line "$box_inner" "$box_inner" \
    " ${c_crimson}${c_bold}++${c_rst} ${c_brass}${c_bold}MACHINE-RITES${c_rst}${hsp}${c_slate}${imp_date}${c_rst} ${c_crimson}${c_bold}++${c_rst} " \
    "$c_frame" "$c_rst" "$vbar"
  panel_lines+=( "$p_line" )

  # Row 2: interior dim divider
  panel_lines+=( "${c_frame}${ml}${c_slate}${drule}${c_frame}${mr}${c_rst}" )

  # Row 3: VESSEL
  local v_full="${host} (${kernel})" v_trunc=""
  _machine_spirit_trunc v_trunc "$v_full" "$max_val" "$ellip"
  local v_vis="  VESSEL      ${v_trunc}"
  local v_col=""
  if [[ "$v_trunc" == "$v_full" ]]; then
    v_col="  ${c_slate}VESSEL${c_rst}      ${c_cyan}${host}${c_rst} ${c_slate}(${kernel})${c_rst}"
  else
    v_col="  ${c_slate}VESSEL${c_rst}      ${c_cyan}${v_trunc}${c_rst}"
  fi
  _machine_spirit_pad_into p_line "${#v_vis}" "$box_inner" "$v_col" "$c_frame" "$c_rst" "$vbar"
  panel_lines+=( "$p_line" )

  # Row 4: ACOLYTE (+ optional tmux/ssh session badge)
  local sess_tag=""
  [[ -n "${TMUX:-}" ]] && sess_tag="tmux"
  [[ -z "$sess_tag" && -n "${SSH_CONNECTION:-}" ]] && sess_tag="ssh"
  local a_base="${user} ${sep} bash ${bash_ver}"
  local a_full="$a_base"
  if [[ -n "$sess_tag" && $(( ${#a_base} + 3 + ${#sess_tag} )) -le max_val ]]; then
    a_full="${a_base} ${sep} ${sess_tag}"
  fi
  local a_trunc=""
  _machine_spirit_trunc a_trunc "$a_full" "$max_val" "$ellip"
  local a_vis="  ACOLYTE     ${a_trunc}"
  local a_col=""
  if [[ "$a_trunc" == "$a_full" ]]; then
    a_col="  ${c_slate}ACOLYTE${c_rst}     ${user} ${c_slate}${sep}${c_rst} bash ${bash_ver}"
    [[ -n "$sess_tag" && "$a_full" != "$a_base" ]] && a_col+=" ${c_slate}${sep}${c_rst} ${c_cyan}${sess_tag}${c_rst}"
  else
    a_col="  ${c_slate}ACOLYTE${c_rst}     ${a_trunc}"
  fi
  _machine_spirit_pad_into p_line "${#a_vis}" "$box_inner" "$a_col" "$c_frame" "$c_rst" "$vbar"
  panel_lines+=( "$p_line" )

  # Row 5: VIGIL (uptime + load)
  local u_full="${up_str} ${sep} load ${load1}" u_trunc=""
  _machine_spirit_trunc u_trunc "$u_full" "$max_val" "$ellip"
  local u_vis="  VIGIL       ${u_trunc}"
  local u_col=""
  if [[ "$u_trunc" == "$u_full" ]]; then
    u_col="  ${c_slate}VIGIL${c_rst}       ${up_str} ${c_slate}${sep}${c_rst} ${c_slate}load${c_rst} ${load1}"
  else
    u_col="  ${c_slate}VIGIL${c_rst}       ${u_trunc}"
  fi
  _machine_spirit_pad_into p_line "${#u_vis}" "$box_inner" "$u_col" "$c_frame" "$c_rst" "$vbar"
  panel_lines+=( "$p_line" )

  # Row 6: COGITATION (10-cell smooth micro-gauge + % + GiB)
  local bar_col="" bar_vis="" bar_fill="$c_green"
  if (( mem_pct >= 85 )); then
    bar_fill="$c_crimson"
  elif (( mem_pct >= 65 )); then
    bar_fill="$c_brass"
  fi
  _machine_spirit_mem_bar bar_col bar_vis "$mem_pct" "$use_utf8" "$bar_fill" "$c_slate" "$c_rst"
  local m_vis="" m_col=""
  if [[ -n "$bar_vis" ]]; then
    local m_tail="${mem_pct}% ${sep} ${mem_str}"
    local m_plain="${bar_vis} ${m_tail}"
    if (( ${#m_plain} <= max_val )); then
      m_vis="  COGITATION  ${m_plain}"
      m_col="  ${c_slate}COGITATION${c_rst}  ${bar_col} ${bar_fill}${mem_pct}%${c_rst} ${c_slate}${sep}${c_rst} ${mem_str}"
    else
      local m_short="${mem_pct}% (${mem_str%% *})"
      _machine_spirit_trunc m_short "$m_short" "$max_val" "$ellip"
      m_vis="  COGITATION  ${m_short}"
      m_col="  ${c_slate}COGITATION${c_rst}  ${bar_fill}${m_short}${c_rst}"
    fi
  else
    m_vis="  COGITATION  unknown"
    m_col="  ${c_slate}COGITATION${c_rst}  unknown"
  fi
  _machine_spirit_pad_into p_line "${#m_vis}" "$box_inner" "$m_col" "$c_frame" "$c_rst" "$vbar"
  panel_lines+=( "$p_line" )

  # Row 7: SPIRIT (status dot + bold dynamic mood)
  local s_trunc=""
  _machine_spirit_trunc s_trunc "$spirit_txt" "$(( max_val - 2 ))" "$ellip"
  local s_vis="  SPIRIT      ${dot} ${s_trunc}"
  local s_col="  ${c_slate}SPIRIT${c_rst}      ${spirit_col}${dot} ${c_bold}${s_trunc}${c_rst}"
  _machine_spirit_pad_into p_line "${#s_vis}" "$box_inner" "$s_col" "$c_frame" "$c_rst" "$vbar"
  panel_lines+=( "$p_line" )

  # Row 8: interior dim divider
  panel_lines+=( "${c_frame}${ml}${c_slate}${drule}${c_frame}${mr}${c_rst}" )

  # Rows 9-10: editorial hanging-indent litany or contextual whisper
  local l0_vis="" l0_col="" l1_vis="" l1_col=""
  _machine_spirit_format_litany l0_vis l0_col l1_vis l1_col \
    "$dispatch" "$(( box_inner - 5 ))" "$use_utf8" "$ellip" \
    "$c_crimson" "$c_brass" "$c_slate" "$c_bold" "$c_italic" "$c_rst"
  _machine_spirit_pad_into p_line "${#l0_vis}" "$box_inner" "$l0_col" "$c_frame" "$c_rst" "$vbar"
  panel_lines+=( "$p_line" )
  if [[ -n "$l1_vis" ]]; then
    _machine_spirit_pad_into p_line "${#l1_vis}" "$box_inner" "$l1_col" "$c_frame" "$c_rst" "$vbar"
    panel_lines+=( "$p_line" )
  else
    _machine_spirit_pad_into p_line 0 "$box_inner" "" "$c_frame" "$c_rst" "$vbar"
    panel_lines+=( "$p_line" )
  fi

  # Row 11: embedded Form / Purity-Seal Gothic bottom border
  local foot_line=""
  _machine_spirit_footer_into foot_line "$box_inner" "$form_tag" "$seal_tag" \
    "$bl" "$br" "$hbar" "$c_frame" "$c_brass" "$seal_col" "$c_rst"
  panel_lines+=( "$foot_line" )

  local out="" i
  for (( i = 0; i < 12; i++ )); do
    out+="${skull_lines[$i]}${gap}${panel_lines[$i]}"$'\n'
  done
  printf '%s' "$out"
}

# Auto-display on interactive TTY login/terminal open unless silenced or automated.
if [[ $- == *i* && -t 1 && -n "${TERM:-}" && "${TERM}" != "dumb" \
      && "${MACHINE_SPIRIT_QUIET:-0}" != "1" && "${MACHINE_SPIRIT_ENABLE:-1}" != "0" \
      && -z "${CI:-}${CLAUDECODE:-}${CURSOR_AGENT:-}${CODEX_CLI:-}${INSIDE_EMACS:-}" ]]; then
  if [[ "${MACHINE_SPIRIT_ONCE:-0}" == "1" ]]; then
    if [[ "${_MACHINE_SPIRIT_SHOWN:-0}" != "1" ]]; then
      export _MACHINE_SPIRIT_SHOWN=1
      machine-spirit
    fi
  else
    machine-spirit
  fi
fi
