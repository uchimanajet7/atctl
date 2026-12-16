# Scheduling is local. The project Sequence owns PDP activation and the
# complete modem exchange, including URCs split across USB reads.
sequence_name="soracom-${communication:l}-check"
typeset -r sequence_file="$project_root/examples/sequences/soracom.toml"
typeset -a sequence_flags=(--yes)
case $communication in
  PING)
    destination_label=pong.soracom.io
    sequence_policy=communication
    sequence_flags+=(--timeout 270)
    integer ping_verified=0 ping_sent=0 ping_received=0 ping_lost=0 ;;
  NTP) destination_label=100.127.0.123 sequence_policy=allow-unknown ;;
  DNS) destination_label=ntp.soracom.io sequence_policy=allow-unknown ;;
  TCP)
    sequence_name=soracom-unified-endpoint-tcp-send-check
    destination_label=unified.soracom.io:23080
    sequence_policy=communication ;;
  *) return 1 ;;
esac
readonly sequence_name
if [[ $sequence_policy == allow-unknown ]]; then sequence_flags+=(--allow-unknown); fi

matches_sequence() {
  [[ $(field "$1" operation.kind string) == sequence &&
     $(field "$1" operation.name string) == "$sequence_name" &&
     $(field "$1" operation.definition.origin string) == file &&
     $(field "$1" operation.definition.path string) == "$sequence_file" ]]
}

prepare_communication() {
  local f="$work/show"
  [[ -r $sequence_file ]] &&
    atctl sequence show "$sequence_name" --sequence-file "$sequence_file" --json > "$f" &&
    matches_sequence "$f" && review_matches_policy "$f" "$sequence_policy" ||
    { issue 定義の確認 "${communication}の定義と承認区分を照合できません。" "atctl と $sequence_file を確認してください。"; return 1; }
}

check_dns_cache() {
  check_query dns-cache-quectel 'DNSキャッシュ設定の確認' '^\+QICFG: *"dns/cache", *[01]$' \
    'DNSキャッシュ設定を確認できません' || return 1
  local enabled=無効
  [[ $reply_lines[1] == *1 ]] && enabled=有効
  event 確認済み DNSキャッシュ設定 "${enabled}（照会のみ）"
}

# JSON status comes from atctl. Extract display values only from the modem
# section of the selected operation. Analysis and Notes are never replies.
read_communication() {
  local text line section='' phase command_line='' result_label=結果
  local summary='^\+QPING: *0,([0-9]+),([0-9]+),([0-9]+),[0-9]+,[0-9]+,[0-9]+$'
  local time_line='^\+QNTP: *0,"([^"]+)"$'
  local header='^\+QIURC: *"dnsgip",0,([0-9]+),([0-9]+)$'
  local address_line='^\+QIURC: *"dnsgip","[^"]+"$'
  local counters='^\+QISEND: *([0-9]+) *, *([0-9]+) *, *([0-9]+)$'
  integer active=0 accepted=0 complete=0 addresses=0
  [[ $communication == PING ]] && result_label=最終集計
  [[ $communication == TCP ]] && result_label=TCP確認応答
  [[ $(field "$1" masked bool) == true ]] || return 1
  text=$(field "$1" transcript string) || return 1
  for line in "${(@f)text}"; do
    line=${${line##[[:space:]]#}%%[[:space:]]#}
    case $line in
      '') continue ;;
      'Command:'|'Modem response:') section=$line; continue ;;
      'Payload:') section='' command_line=$line; continue ;;
      'Step '*|'Analysis:'|'Notes:'|'Result:'*|'Decoded SMS:') section=''; continue ;;
    esac
    if [[ $section == 'Command:' ]]; then
      # The masked Command block has one operator line. Do not copy
      # arguments, modem echoes, analysis, or the separate Payload block.
      section=''
      [[ $line == '> AT+'* ]] || return 1
      command_line=${line#'> '}
      case "$communication:$command_line" in
        *:'AT+QIACT?')
          used_commands+=("$command_line")
          context_action='PDPコンテキスト1は有効化済み'
          continue ;;
        *:AT+QIACT=([1-9]|1[0-6]))
          used_commands+=("$command_line")
          context_action="PDPコンテキスト${command_line#*=}を有効化"
          continue ;;
        PING:AT+QPING=*|NTP:AT+QNTP=*|DNS:AT+QIDNSGIP=*|TCP:AT+QIOPEN=*) (( ++active == 1 )) || return 1 ;;
        TCP:AT+QISEND=*,0) complete=0 ;;
        TCP:AT+QISEND=*|TCP:AT+QIRD=*|TCP:AT+QICLOSE=*) (( active )) || return 1 ;;
        *) return 1 ;;
      esac
      used_commands+=("${command_line%%=*}")
      continue
    fi
    [[ $section == 'Modem response:' ]] || continue
    if [[ $line =~ $pdp_deact_pattern ]]; then
      if (( !active )); then phase="${communication}送信前"
      elif (( complete )); then phase="${result_label}受信後"
      else phase="${result_label}受信前"; fi
      event 注意 "PDPコンテキスト$match[1]の無効化通知" "$phase" || return 1
      continue
    fi
    (( active )) || continue
    if [[ $communication == TCP ]]; then
      # atctl may repeat the counter query. Only its last reply is final.
      if [[ $line == 'SEND OK' && $command_line == 'Payload:' ]]; then
        accepted=1
      elif [[ $command_line == AT+QISEND=*,0 && $line == '+QISEND:'* ]]; then
        [[ $line =~ $counters ]] || return 1
        complete=0
        if [[ $match[1] == "$payload_bytes" && $match[2] == "$payload_bytes" && $match[3] == 0 ]]; then
          complete=1
        fi
      fi
      continue
    fi
    if [[ $line == "$command_line" ]] && (( !accepted )); then continue; fi
    if [[ $line == OK ]]; then (( ++accepted == 1 )) || return 1; continue; fi
    (( accepted && !complete )) || return 1
    case $communication in
      PING)
        if [[ $line =~ $summary ]]; then
          sent=$match[1] received=$match[2] lost=$match[3]
          (( sent > 0 && received + lost == sent )) || return 1
          complete=1
        elif [[ $line != '+QPING:'* ]]; then return 1; fi ;;
      NTP)
        [[ $line =~ $time_line ]] || return 1
        ntp_time=$match[1] complete=1 ;;
      DNS)
        if [[ $line =~ $header ]] && (( !dns_count )); then
          dns_count=$match[1] ttl=$match[2]
          (( dns_count > 0 )) || return 1
        elif [[ $line =~ $address_line ]] && (( dns_count )); then
          (( ++addresses == dns_count )) && complete=1
        else return 1; fi ;;
    esac
  done
  (( active && accepted && complete ))
}

steps_match() {
  local file=$1 expected=$2
  if [[ $communication != TCP ]]; then
    [[ $(field "$file" steps array) == 2 && $(field "$file" steps.0.status string) == ok &&
       $(field "$file" steps.1.status string) == "$expected" ]]
    return
  fi
  # Require the complete public Sequence result, including ACK and socket close.
  local -a ids=(activate-context open-socket start-payload-send write-payload query-send-ack read-buffer close-socket)
  local id
  integer i=0
  [[ $(field "$file" steps array) == $#ids ]] || return 1
  for id in "${ids[@]}"; do
    [[ $(field "$file" steps.$i.id string) == "$id" && $(field "$file" steps.$i.status string) == ok ]] || return 1
    (( ++i ))
  done
}

# Only a matching, masked execution and its terminal step can confirm
# a failed exchange. A timeout or inconsistent reply leaves delivery unknown.
confirmed_failure() {
  local file=$1 last verdict key
  [[ $(field "$file" masked bool) == true ]] || return 1
  last=$(field "$file" steps array) || return 1
  (( last > 0 )) || return 1
  local step="steps.$(( last - 1 )).status"
  case $(/usr/bin/plutil -type status "$file" 2>/dev/null) in
    string)
      verdict=$(field "$file" status string) || return 1
      [[ ( $verdict == error || $verdict == no-carrier ) &&
         $(field "$file" "$step" string) == "$verdict" ]] ;;
    dictionary)
      for key in cme-error cms-error; do
        verdict=$(field "$file" "status.$key" string) || continue
        [[ -n $verdict && $(field "$file" "$step.$key" string) == "$verdict" ]] && return 0
      done
      return 1 ;;
    *) return 1 ;;
  esac
}

send_communication() {
  local due=$1 end=$2 response="$work/communication.json" log_detail='' ntp_time=''
  local context_action=''
  local payload='' send_label='' action="${communication}通信"
  local -a rc flags=("${sequence_flags[@]}")
  # read_communication appends in order. Repeated ACK queries appear once.
  local -aU used_commands=()
  integer payload_bytes=0 send_number=$(( communication_runs + 1 ))
  integer sent=0 received=0 lost=0 dns_count=0 ttl=0
  recheck_target || return 1
  (( EPOCHSECONDS < end )) || return 0
  if [[ $communication == DNS ]]; then
    check_dns_cache || return 1
    (( EPOCHSECONDS < end )) || return 0
  fi
  local_clock "$due" || return 1
  if [[ $communication == TCP ]]; then
    send_label="　送信番号 $send_number"
    printf -v payload '{"atctl_lte_seq":%d}' "$send_number" || return 1
    payload_bytes=${#payload}
    flags+=(--param "payload=$payload")
  fi
  detailed_event "$sequence_name　$sequence_file" 実行中 "$action" "$destination_label$send_label　予定 $REPLY" || return 1
  communication_runs=$send_number
  atctl sequence run "$sequence_name" --sequence-file "$sequence_file" "${usb[@]}" \
    --json "${flags[@]}" 2>&1 > "$response" | watch_notices "${action}の応答"
  rc=("${pipestatus[@]}")
  # Capture the return of atctl before parsing its transcript.
  send_finished=$EPOCHREALTIME
  local expected=ok
  integer exit_code=0
  if (( rc[2] == 0 )) && matches_sequence "$response" && read_communication "$response"; then
    # require_ping_success treats a complete all-lost summary as failure.
    if [[ $communication == PING ]] && (( !received )); then expected=error exit_code=1; fi
    if (( rc[1] == exit_code )) && [[ $(field "$response" status string) == "$expected" ]] &&
        steps_match "$response" "$expected"; then
      [[ $expected == ok ]] && (( ++communication_success ))
      local verdict=成功 value=''
      case $communication in
        PING)
          (( ++ping_verified, ping_sent += sent, ping_received += received, ping_lost += lost ))
          value="送信 $sent・受信 $received・損失 $lost"
          if (( ! received )); then
            verdict=失敗
            value="応答なし　$value"
            (( ++communication_failed ))
          fi ;;
        NTP) value=$ntp_time ;;
        DNS) value="アドレス ${dns_count}件・TTL ${ttl}秒" ;;
        TCP) value="確認応答受信・送信番号${send_number}・${payload_bytes}バイト・切断済み" ;;
      esac
      detailed_event "$context_action" "$verdict" "$action" "$value" || return 1
      if [[ $communication == NTP ]]; then detail 時計変更 なし || return 1; fi
      if [[ $communication == PING ]] && (( lost )); then
        if (( ! received )); then
          detail 後続処理 '通信後の測定は行いません。定期測定の予定は変わりません。' || return 1
        else
          event 注意 "$action" "${lost}件の損失があります。" || return 1
        fi
      fi
      show_commands "${used_commands[@]}"
      return $?
    fi
  fi
  if (( rc[1] == 1 && rc[2] == 0 )) && matches_sequence "$response" && confirmed_failure "$response"; then
    (( ++communication_failed ))
    event 失敗 "$action" "通信手順がエラーで終了しました。$send_label"
  else
    (( ++communication_unverified ))
    event 結果不明 "$action" "通信の成否を確認できません。$send_label"
  fi
  detail 後続処理 '後続の走査・通信を停止しました。'
  # A transcript can contain a command even if its USB write failed.
  if (( $#used_commands )); then
    detail '記録上のコマンド（完了未確認）' "${(j:　:)used_commands}"
  fi
  detail マスク済みログ "$output_dir/atctl/logs"
  detail 対処 '通信の記録を確認してから再開してください。'
  return 1
}

communication_summary() {
  local method
  printf -v method '%-8s' "$communication"
  section '通信結果（回）' &&
    result_row '通信方式' "$method" 実行 "$communication_runs" info 成功 "$communication_success" ok \
      失敗 "$communication_failed" error 結果不明 "$communication_unverified" error || return 1
  if [[ $communication == PING ]]; then
    detail "PING集計（確認済み ${ping_verified}回）" "送信 $ping_sent・受信 $ping_received・損失 $ping_lost"
  fi
}

# Absolute deadlines are independent of the scan interval. The scan wins a
# tie. Coalesce elapsed slots and never launch a new request at the end.
communicate_before() {
  integer boundary=$1 upcoming=$2 now until_next previous_success
  local send_finished
  while (( next_communication && next_communication < boundary )); do
    now=$EPOCHSECONDS
    (( now < boundary )) || return 0
    if (( next_communication > now )); then
      wait_for_slot "$next_communication" "$upcoming" "${communication}まで" || return 1
      continue
    fi
    previous_success=$communication_success
    send_communication "$next_communication" "$window_end" || return 1
    # A verified all-lost PING or a skipped send also returns zero.
    if (( scan_after_send && communication_success > previous_success )); then
      scan_after_success "$send_finished" "$upcoming" || return 1
    fi
    now=$EPOCHSECONDS
    until_next=$(( communication_interval - (now - start) % communication_interval ))
    if (( until_next >= window_end - now )); then next_communication=0
    else next_communication=$(( now + until_next )); fi
  done
  return 0
}
