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
    { event "${communication}の定義と承認区分を照合できません。atctl と $sequence_file を確認してください。" error; return 1; }
}

check_dns_cache() {
  check_query dns-cache-quectel 'DNSキャッシュ設定を確認します' '^\+QICFG: *"dns/cache", *[01]$' \
    'DNSキャッシュ設定を確認できません' || return 1
  local enabled=無効
  [[ $reply_lines[1] == *1 ]] && enabled=有効
  event "DNSキャッシュ設定　${enabled}（照会のみ）"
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
      event "PDPコンテキスト$match[1]の無効化通知（$phase）" warn || return 1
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

send_communication() {
  local due=$1 end=$2 response="$work/communication.json" log_detail='' ntp_time=''
  local context_action='' loss_kind=info
  local payload='' send_label='' action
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
  case $communication in
    PING) action='PINGを実行します' ;;
    NTP) action='NTPで時刻を取得します' ;;
    DNS) action='DNSで名前解決します' ;;
    TCP) action='TCP通信を開始します' ;;
  esac
  detailed_event "$sequence_name　$sequence_file" "${action}${send_label}　$destination_label　予定 $REPLY" || return 1
  communication_runs=$send_number
  atctl sequence run "$sequence_name" --sequence-file "$sequence_file" "${usb[@]}" \
    --json "${flags[@]}" 2>&1 > "$response" | watch_notices "${communication}応答待ち"
  rc=("${pipestatus[@]}")
  local expected=ok
  integer exit_code=0
  if (( rc[2] == 0 )) && matches_sequence "$response" && read_communication "$response"; then
    # require_ping_success treats a complete all-lost summary as failure.
    if [[ $communication == PING ]] && (( !received )); then expected=error exit_code=1; fi
    if (( rc[1] == exit_code )) && [[ $(field "$response" status string) == "$expected" ]] &&
        steps_match "$response" "$expected"; then
      log_detail=${context_action:+　$context_action}
      [[ $expected == ok ]] && (( ++communication_success ))
      case $communication in
        PING)
          (( ++ping_verified, ping_sent += sent, ping_received += received, ping_lost += lost ))
          (( lost )) && loss_kind=warn
          local verdict='PING疎通成功' kind=ok
          (( received )) || { verdict='PING応答なし'; kind=warn; }
          event "$verdict" "$kind" "　送信 $sent　受信 $received　" info "損失 $lost" "$loss_kind" ;;
        NTP) event 'NTP取得成功' ok "　${ntp_time}（モデムの時計は変更していません）" ;;
        DNS) event 'DNS名前解決成功' ok "　アドレス $dns_count 件　TTL $ttl 秒" ;;
        TCP) event 'TCP確認応答を受信しました' ok "$send_label　$payload_bytes バイト" ;;
      esac || return 1
      show_commands "${used_commands[@]}"
      return $?
    fi
  fi
  event "${communication}の結果を確認できません。後続の走査・通信を停止しました。" error \
    "${send_label}　マスク済みログ $output_dir/atctl/logs"
  # A transcript can contain a command even if its USB write failed.
  if (( $#used_commands )); then
    event "記録上のコマンド（完了未確認）　${(j:　:)used_commands}" warn
  fi
  return 1
}

communication_summary() {
  integer failures=$(( communication_runs - communication_success ))
  local kind=info
  (( failures )) && kind=warn
  event "${communication}通信　実行 $communication_runs 回　成功 $communication_success 回　" info "失敗 $failures 回" "$kind" || return 1
  if [[ $communication == PING ]]; then
    local loss_kind=info
    (( ping_lost )) && loss_kind=warn
    event "PING集計（確認済み $ping_verified 回）　送信 $ping_sent　受信 $ping_received　" info "損失 $ping_lost" "$loss_kind"
  fi
}

# Absolute deadlines are independent of the scan interval. The scan wins a
# tie. Coalesce elapsed slots and never launch a new request at the end.
communicate_before() {
  integer boundary=$1 upcoming=$2 now until_next
  while (( next_communication && next_communication < boundary )); do
    now=$EPOCHSECONDS
    (( now < boundary )) || return 0
    if (( next_communication > now )); then
      wait_for_slot "$next_communication" "$upcoming" "${communication}まで" || return 1
      continue
    fi
    send_communication "$next_communication" "$window_end" || return 1
    now=$EPOCHSECONDS
    until_next=$(( communication_interval - (now - start) % communication_interval ))
    if (( until_next >= window_end - now )); then next_communication=0
    else next_communication=$(( now + until_next )); fi
  done
  return 0
}
