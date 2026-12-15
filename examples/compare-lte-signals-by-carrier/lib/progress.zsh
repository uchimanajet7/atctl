# Display only. Scheduling and the modem reply stream stay with their callers.
progress=auto
integer live=0 live_width=0

# Use minutes only for whole minutes. The scheduling inputs remain seconds.
interval_label() {
  if (( $1 % 60 == 0 )); then REPLY="$(( $1 / 60 ))分"
  else REPLY="${1}秒"; fi
}

# Static lines survive the next clock redraw. Break at command boundaries
# on narrow terminals. Keep the log and redirected output on one line.
show_commands() {
  (( $# )) || return 0
  local log_detail='' label=使用コマンド cmd rendered
  rendered=$label
  # Ten columns for the timestamp and two per Japanese character.
  integer width=${COLUMNS:-80} used=$(( 10 + 2 * $#label ))
  for cmd in "$@"; do
    if (( live && used + 2 + $#cmd >= width )); then
      rendered+=$'\n'
      used=0
    fi
    rendered+="　$cmd"
    (( used += 2 + $#cmd ))
  done
  write_event "$rendered" "$label　${(j:　:)@}"
}

# Keep the relative time on one line even on a narrow terminal. Erase using
# spaces so a terminal without color needs no escape sequence.
clear_clock() {
  (( live_width )) || return 0
  printf '\r%*s\r' "$live_width" '' >&2
  live_width=0
}
draw_clock() {
  local label=$1 prefix=$2 clock
  integer seconds=$3 width=${COLUMNS:-80}
  (( seconds < 0 )) && seconds=0
  printf -v clock '%02d:%02d:%02d' $((seconds / 3600)) $((seconds / 60 % 60)) $((seconds % 60))
  # A conservative two columns per character covers Japanese labels.
  local line="$label　$prefix $clock"
  (( width > 0 )) || width=80
  if (( 2 * $#line >= width )); then line="$prefix $clock"; fi
  if (( 2 * $#line >= width )); then line=$clock; fi
  (( $#line < width )) || return 0
  printf '\r%s' "$line" >&2
  live_width=$(( 2 * $#line < width ? 2 * $#line : $#line ))
}

# Preserve stderr notices while the command is running. A timeout belongs
# to the display only. The caller still checks both pipeline exit statuses.
watch_notices() {
  local label=$1 block
  integer since=$EPOCHSECONDS rc partial=0
  if (( ! live )); then
    /usr/bin/tee -a "$output_dir/collection-events.log" >&2
    return $?
  fi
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
        4) (( partial )) || draw_clock "$label" 経過 $(( EPOCHSECONDS - since )) ;;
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
  local label=$3 plan='' suffix=''
  local -F 6 remaining_seconds
  (( left > 0 )) || return 0
  if (( next_scan )); then
    local_clock "$next_scan" || return 1
    plan="次の測定 $slot/$slots $REPLY　"
  fi
  if (( next_communication && next_communication < window_end )); then
    local_clock "$next_communication" || return 1
    (( next_communication == next_scan )) && suffix='（測定後）'
    plan+="次の$communication $REPLY$suffix　"
  fi
  local_clock "$window_end" || return 1
  event "待機中　${plan}終了予定 $REPLY" || return 1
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
