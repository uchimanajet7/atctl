# Display only. Scheduling and the modem reply stream stay with their callers.
progress=auto
integer live=0 live_width=0

# Keep the same words in the terminal, redirected output and event log.
# Only the terminal gets padding, ANSI styling, wrapping and a live clock.
use_color() { [[ -t 2 && -z ${NO_COLOR:-} && ${TERM:-} != dumb ]]; }
style_text() {
  REPLY=$2
  use_color || return 0
  case $1 in
    ok)    REPLY=$'\e[32m'"$2"$'\e[0m' ;;
    warn)  REPLY=$'\e[33m'"$2"$'\e[0m' ;;
    error) REPLY=$'\e[31m'"$2"$'\e[0m' ;;
  esac
}

# All the fixed labels are ASCII and Japanese. Never truncate a long value.
display_width() {
  local wide=${1//[[:ascii:]]/}
  REPLY=$(( ${#1} + ${#wide} ))
}
narrow_terminal() { [[ -t 2 ]] && (( ${COLUMNS:-80} < 72 )); }

write_event() {
  local REPLY stamp prefix='' suffix=$'\n'
  [[ ${3:-} != prompt ]] || suffix=' '
  timestamp || return 1
  stamp=$REPLY
  [[ ${3:-} == detail ]] || prefix="${stamp[12,19]}  "
  print -rnu2 -- "$prefix$1$suffix" || return 1
  # Argument and startup errors can precede the recording directory.
  [[ -n ${work:-} ]] || return 0
  print -r -- "$stamp  $program  $2${log_detail:-}" >> "$output_dir/collection-events.log"
}

event() {
  local REPLY state=$1 operation=$2 value=${3:-} kind=info tag="[$1]" row space='  '
  case $state in
    確認済み|成功|完了) kind=ok ;;
    注意|入力待ち|欠測|未実行|取消) kind=warn ;;
    停止) kind=${4:-warn} ;;
    失敗|結果不明) kind=error ;;
    準備中|情報|実行中|待機中) ;;
    *) return 1 ;;
  esac
  style_text "$kind" "$tag"
  row=$REPLY
  if ! narrow_terminal; then
    display_width "$tag"
    printf -v space '%*s' $((12 - REPLY)) ''
  fi
  # Include the time, actual padding and prompt space when checking line width.
  display_width "$tag$space$operation"
  integer width=$(( 10 + REPLY ))
  if [[ -t 2 && ${4:-} == prompt ]] && (( width + 1 >= ${COLUMNS:-80} )); then
    space=$'\n  '
  fi
  row+="$space$operation"
  if [[ -n $value ]]; then
    display_width "$operation"
    printf -v space '%*s' $(( REPLY < 18 ? 20 - REPLY : 2 )) ''
    display_width "$space$value"
    if [[ -t 2 ]] && (( width + REPLY >= ${COLUMNS:-80} )); then
      space=$'\n  '
    fi
    row+="$space$value"
  fi
  write_event "$row" "$tag $operation${value:+　$value}" "${4:-}"
}
detailed_event() {
  local log_detail=${1:+　$1}
  shift
  event "$@"
}

# Indented values and table rows belong to the preceding event.
detail() {
  local REPLY label=$1 value=${2:-} indent='          ' space='  ' line
  if narrow_terminal; then indent='  '; fi
  if [[ -n $value ]]; then
    display_width "$label"
    if (( REPLY < 14 )) && ! narrow_terminal; then printf -v space '%*s' $((16 - REPLY)) ''; fi
    line="$indent$label$space$value"
    display_width "$line"
    if [[ -t 2 ]] && (( REPLY >= ${COLUMNS:-80} )); then line="$indent$label"$'\n  '"$value"; fi
  else
    line="$indent$label"
  fi
  write_event "$line" "$label${value:+  $value}" detail
}
section() { write_event "$1" "$1" detail; }
problem() { event 失敗 "${task:-$program}" "$*"; return 1; }
elapsed_label() {
  if (( $1 >= 60 )); then REPLY="$(( $1 / 60 ))分$(( $1 % 60 ))秒"
  else REPLY="${1}秒"; fi
}
completed_file() {
  local label=$1
  elapsed_label "$2"
  local elapsed="$REPLY（$3から保存まで）"
  event 完了 "$label" && detail 所要時間 "$elapsed" && detail 保存先 "$saved_file"
}

# Use minutes only for whole minutes. The scheduling inputs remain seconds.
interval_label() {
  if (( $1 % 60 == 0 )); then REPLY="$(( $1 / 60 ))分"
  else REPLY="${1}秒"; fi
}

# A triple is a column title, count and style. Keep plain log rows complete.
result_row() {
  local REPLY heading=$1 name=$2 title count kind cell plain=$2 styled=$2
  integer show_header=$(( $#heading > 0 || $#name == 0 ))
  shift 2
  if narrow_terminal; then
    [[ -z $name ]] || section "${name%% *}" || return 1
    for title count kind in "$@"; do
      detail "$title" "${count}回" || return 1
    done
    return 0
  fi
  for title count kind in "$@"; do
    (( count > 0 )) || kind=info
    heading+="    $title"
    printf -v cell '%*d' "$(( 4 + 2 * $#title ))" "$count"
    plain+="$cell"
    style_text "$kind" "$cell"
    styled+="$REPLY"
  done
  if (( show_header )); then section "$heading" || return 1; fi
  write_event "$styled" "$plain" detail
}

show_commands() {
  (( $# )) || return 0
  local REPLY label=使用コマンド cmd line='          使用コマンド    ' join=''
  if narrow_terminal; then line='  使用コマンド  '; fi
  for cmd in "$@"; do
    display_width "${line##*$'\n'}$join$cmd"
    if [[ -t 2 ]] && (( REPLY >= ${COLUMNS:-80} )); then join=$'\n  '; fi
    line+="$join$cmd"
    join='　'
  done
  write_event "$line" "$label　${(j:　:)@}" detail
}

clear_clock() {
  (( live_width )) || return 0
  printf '\r%*s\r' "$live_width" '' >&2
  live_width=0
}
draw_clock() {
  local REPLY label=$1 prefix=$2 clock line
  integer seconds=$3 width=${COLUMNS:-80}
  (( seconds < 0 )) && seconds=0
  printf -v clock '%02d:%02d:%02d' $((seconds / 3600)) $((seconds / 60 % 60)) $((seconds % 60))
  line="  $label　$prefix $clock"
  display_width "$line"
  if (( REPLY >= width )); then line="$prefix $clock"; display_width "$line"; fi
  if (( REPLY >= width )); then line=$clock; display_width "$line"; fi
  (( REPLY < width )) || return 0
  live_width=$REPLY
  printf '\r%s' "$line" >&2
}

# Preserve stderr notices while the command is running. A timeout belongs
# to the display only. The caller still checks both pipeline exit statuses.
watch_notices() {
  local label=$1 block
  integer since=$EPOCHSECONDS rc partial=0 waiting=0
  {
    while true; do
      sysread -i 0 -t 1 -s 4096 block
      rc=$?
      case $rc in
        0)
          clear_clock
          print -rnu2 -- "$block" || return 1
          print -rn -- "$block" >> "$output_dir/collection-events.log" || return 1
          if [[ $block == *$'\n' ]]; then partial=0; else partial=1; fi ;;
        4)
          (( partial )) && continue
          if (( ! waiting )); then
            event 待機中 "$label" || return 1
            waiting=1
          fi
          if (( live )); then draw_clock "$label" 経過 $(( EPOCHSECONDS - since )); fi ;;
        5) return 0 ;;
        *) return 1 ;;
      esac
    done
  } always {
    clear_clock
    if (( partial )); then print -u2; print >> "$output_dir/collection-events.log"; fi
  }
}

# Use the same absolute deadlines as the collector, including communication after
# the last scan. A calendar date is useful only across a day boundary.
local_clock() {
  local when today
  strftime -s when '%Y-%m-%d %H:%M:%S' "$1" || return 1
  strftime -s today '%Y-%m-%d' "$EPOCHSECONDS" || return 1
  REPLY=${when#"$today "}
}
# With no descriptors zselect returns 1 on a timeout. Do not spawn one
# sleep process per tick or change the timestamp of the next operation.
tick() {
  local -a reply
  zselect -t "$1" || [[ $? == 1 ]]
}
wait_for_slot() {
  integer target=$1 next_scan=$2 left=$(( $1 - EPOCHSECONDS )) ticks
  local label=$3 suffix='' breakdown=''
  local -F 6 remaining_seconds
  (( left > 0 )) || return 0
  integer regular_ok=${counts[regular.success]:-0} extra_ok=${counts[extra.success]:-0}
  if (( scan_after_send )); then breakdown="（定期${regular_ok}回・追加${extra_ok}回）"; fi
  event 待機中 次の予定 &&
    detail 測定成功 "$(( regular_ok + extra_ok ))回$breakdown" || return 1
  if (( next_scan )); then
    local_clock "$next_scan" && detail 次の定期測定 "$REPLY（$slot/$slots）" || return 1
  fi
  if (( next_communication && next_communication < window_end )); then
    local_clock "$next_communication" || return 1
    (( next_communication == next_scan )) && suffix='（測定後）'
    detail "次の${communication}通信" "$REPLY$suffix" || return 1
  fi
  local_clock "$window_end" && detail 終了予定 "$REPLY" || return 1
  {
    while (( (left = target - EPOCHSECONDS) > 0 )); do
      if (( live )); then
        draw_clock "$label" あと "$left"
        # Align the final tick to the original second, even on a long wait.
        ticks=100
        if (( left == 1 )); then
          (( ticks = 1 + (target - EPOCHREALTIME) * 100 ))
          (( ticks > 0 )) || continue
        fi
        tick "$ticks" || return 1
      else
        # An integer sleep includes the fractional part of the current
        # second again. After a communication it can miss the last scan.
        remaining_seconds=$(( target - EPOCHREALTIME ))
        (( remaining_seconds > 0 )) || continue
        sleep "$remaining_seconds" || return 1
      fi
    done
  } always {
    clear_clock
  }
}
usb_poll_wait() {
  local label=$1
  integer since=$2
  if (( ! live )); then sleep 2; return $?; fi
  {
    repeat 2 do
      draw_clock "$label" 経過 $(( EPOCHSECONDS - since ))
      tick 100 || return 1
    done
  } always {
    clear_clock
  }
}
