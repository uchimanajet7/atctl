# Shared by the Onyx scripts, all run in zsh -f.
setopt NO_UNSET PIPE_FAIL EXTENDED_GLOB
umask 077
zmodload zsh/datetime && zmodload zsh/system || exit 1
unsetopt MULTIOS
source "$tool_dir/lib/progress.zsh" || exit 1
typeset -r project_root=${tool_dir:h:h}
typeset -r preset_file="$project_root/examples/presets/quectel.toml"
site_json='' run_id='' lte_mask='' remembered=''
typeset -A commands_by_name approvals
integer group_queries=0 scan_after_send=0
output_dir='' interval='' duration='' communication='' communication_interval='' stop_after_empty='' bus='' address='' work='' pending=''
at_interface='' bulk_in='' bulk_out=''
typeset -a usb reply_lines usb_devices
typeset -A usb_ids usb_paths
selected_usb_id='' selected_port_path=''
actual_command='' at_result='' at_rc=0 started='' finished='' scheduled='' saved_file=''
invoked_preset=''
task=$program
typeset -r pdp_deact_pattern='^[+]QIURC:[[:blank:]]*"pdpdeact"[[:blank:]]*,[[:blank:]]*([1-9]|1[0-6])$'
lte_config='AT+QOPSCFG="scancontrol"'

usage() {
  case $mode in
    signals) print -r -- 'Onyxで4G（LTE）の電波を1回、または指定した間隔で測定し、応答をJSONで記録します。' ;;
    operators) print -r -- 'SIMの状態を確認し、絞り込みに使う事業者一覧を1回取得します。通常2〜3分かかります。' ;;
    restart) print -r -- 'Onyx を手動で1回だけ再起動します。通信が切れます。確認 [y/N] で y または yes を入力すると実行し、Returnだけで取り消します。'
      print -r -- '要求受付、USB切断、再検出を確認します。USB番号が変わった場合は、同じ接続経路（port-path）で同じOnyxか確認し、y で新しい番号を保存します。'
      print -r -- 'LTEの復帰は未確認です。待受に戻ってから事業者一覧の取得や測定を開始してください。' ;;
  esac
  print -r -- "使い方: ./$program --output-dir 記録先${schedule_help} [--progress auto|plain]"
  print -r -- "例: ./$program --output-dir \"\$records\""
  if [[ $mode == signals ]]; then
    print -r -- '定期測定は間隔と期間を両方指定します。OKだけの応答で停止する回数は既定1回。自動再起動はしません。'
    print -r -- '定期通信は次のいずれか1つだけを正の整数（秒）で指定します。省略すると電波測定のみです。'
    print -r -- '  --ping-interval-seconds 秒  pong.soracom.io にPING（1回に4要求）'
    print -r -- '  --ntp-interval-seconds 秒   100.127.0.123 から時刻を取得（時計は変更しません）'
    print -r -- '  --dns-interval-seconds 秒   ntp.soracom.io を名前解決（キャッシュ設定を照会）'
    print -r -- '  --tcp-interval-seconds 秒   unified.soracom.io:23080 に {"atctl_lte_seq":1} から順に送信'
    print -r -- '  --scan-after-send          上記の通信が成功するたび、待受を1回確認して直ちに追加走査します。待受を確認できない場合は停止します。'
    print -r -- '通信後の測定は定期測定と同じ場所に保存します。定期測定の番号は進めず、終了時に内訳と合計を表示します。'
    print -r -- 'TCPの連番は起動ごとに1から始まります。SIMグループの転送先にも届く場合があります。'
    print -r -- '定期通信には分割応答に対応した atctl と examples/sequences/soracom.toml を使用します。'
    print -r -- '通信前に方式と宛先、終了後に結果と使用コマンドを表示します。送信本文は表示しません。'
    print -r -- '電波測定は成功・欠測・失敗・未実行・結果不明、通信は実行・成功・失敗・結果不明を別々に集計します。'
    print -r -- '指定時はOnyxのSIM回線を使用し、必要な場合だけPDPコンテキスト1を有効化します。'
    print -r -- '開始時に必要に応じてLTE全バンドを指定し、RSSI出力を1回有効化します。通常の接続方式は変更しません。'
  fi
  print -r -- '表示の見方: 時刻  [状態]  操作  詳細。ATコマンドはスクリプトが実行します。'
  print -r -- '[入力待ち] は回答が必要です。[待機中] は操作不要です。[確認済み] は確認の結果、[成功] は個別の処理、[完了] は手順全体を示します。'
  print -r -- '[失敗] は処理の失敗、[結果不明] は成否が未確認です。[停止] や [取消] の場合は理由と記録先を確認してください。'
  print -r -- '記録先の collection-events.log で進行と結果、atctl/logs/ でマスク済みの応答を確認できます。'
  print -r -- '--progress auto（既定）は端末で残り時間や経過時間を更新します。--progress plain は予定と処理の節目、結果を行ごとに表示します。'
  print -r -- '端末では成功は緑、注意・確認入力・欠測は黄、エラーは赤で表示します。色を消すにはコマンドの先頭に NO_COLOR=1 を付けます。'
  print -r -- '準備: macOS 12以降、atctl、プロジェクト直下の examples/presets/quectel.toml。記録先は地点ごとに分けます。'
  print -r -- '実行中は画面の自動消灯とMac本体のアイドルスリープを防ぎます。MacBookの蓋は開けておいてください。'
  print -r -- '対象: Quectel EG25-G が1台なら自動選択。restart-modem で確認したUSB番号は同じ記録先で引き継ぎます。'
  print -r -- '複数台や未確認の変更時は atctl devices で対象を確認し、--bus 番号 --address 番号 を指定してください。'
  print -r -- 'ATポート: interface 2 のUSB記述子を使用。変更は --interface 番号 --bulk-in 0xNN --bulk-out 0xNN をセットで指定。'
}
issue() {
  event 失敗 "$1" "$2" || return 1
  if [[ -n ${3:-} ]]; then detail 対処 "$3"; fi
}
cancel_restart() {
  event 取消 再起動手順 '再起動要求は未送信です。' &&
    detail 記録先 "$output_dir/collection-events.log"
}

arguments() {
  local seconds_value max_seconds=$(( 9223372036854775807 - EPOCHSECONDS - 1 ))
  while (( $# )); do
    if [[ $1 == --help || $1 == -h ]]; then usage; exit 0; fi
    if [[ $1 == --scan-after-send ]]; then
      [[ $mode == signals ]] || { problem "$program は $1 に対応していません。"; return 1; }
      scan_after_send=1
      shift
      continue
    fi
    if (( $# < 2 )) || [[ -z $2 || $2 == --* ]]; then problem "$1 の値を指定してください。"; return 1; fi
    case $1 in
      --output-dir) output_dir=$2 ;;
      --progress)
        [[ $2 == auto || $2 == plain ]] || { problem '--progress には auto または plain を指定してください。'; return 1; }
        progress=$2 ;;
      --stop-after-empty)
        [[ $mode == signals ]] || { problem "$program は $1 に対応していません。"; return 1; }
        stop_after_empty=${2##0#}
        [[ $2 == <-> && -n $stop_after_empty && ${#stop_after_empty} -le 18 ]] || { problem "$1 に1以上の整数（回）を指定してください。"; return 1; } ;;
      --interval-seconds|--duration-seconds|--ping-interval-seconds|--ntp-interval-seconds|--dns-interval-seconds|--tcp-interval-seconds)
        [[ $mode == signals ]] || { problem "$program は $1 に対応していません。"; return 1; }
        seconds_value=${2##0#}
        [[ $2 == <-> && -n $seconds_value ]] || { problem "$1 の値「$2」には正の整数（秒）を指定してください。"; return 1; }
        if (( ${#seconds_value} > ${#max_seconds} )) ||
          { (( ${#seconds_value} == ${#max_seconds} )) && [[ $seconds_value > $max_seconds ]]; }; then
          problem "$1 の値「$2」はシェルが表現できる日時の範囲を超えています。"; return 1
        fi
        case $1 in
          --interval-seconds) interval=$seconds_value ;;
          --duration-seconds) duration=$seconds_value ;;
          *)
            if [[ -n $communication ]]; then
              problem "定期通信は1つだけ指定してください。--${communication:l}-interval-seconds と $1 が指定されています。"
              return 1
            fi
            communication=${1#--}
            communication=${communication%%-*}
            communication=${communication:u}
            communication_interval=$seconds_value ;;
        esac ;;
      --bus) bus=$2 ;;
      --address) address=$2 ;;
      --interface) at_interface=$2 ;;
      --bulk-in) bulk_in=${2:l} ;;
      --bulk-out) bulk_out=${2:l} ;;
      *) problem "不明なオプション: $1"; return 1 ;;
    esac
    shift 2
  done
  [[ -n $output_dir ]] || { problem '--output-dir で記録先を指定してください。'; return 1; }
  if (( scan_after_send )) && [[ -z $communication ]]; then
    problem '--scan-after-send には PING・NTP・DNS・TCP のいずれか1つの通信間隔を指定してください。'; return 1
  fi
  if [[ -n $communication && ( -z $interval || -z $duration ) ]]; then
    problem "--${communication:l}-interval-seconds $communication_interval は定期測定用です。--interval-seconds と --duration-seconds を両方指定してください。"; return 1
  fi
  if [[ -n $interval || -n $duration ]]; then
    [[ -n $interval && -n $duration ]] || { problem '測定間隔と収集期間を両方指定してください。'; return 1; }
    stop_after_empty=${stop_after_empty:-1}
  elif [[ -n $stop_after_empty ]]; then
    problem '--stop-after-empty は定期測定用です。測定間隔と収集期間も指定してください。'; return 1
  fi
  if [[ -n $bus || -n $address ]]; then
    [[ $bus == <0-255> && $address == <0-255> ]] || { problem '--bus と --address を両方指定してください（0〜255）。'; return 1; }
  fi
  if [[ -n $at_interface || -n $bulk_in || -n $bulk_out ]]; then
    [[ $at_interface == <0-255> && $bulk_in == 0x[[:xdigit:]][[:xdigit:]] && $bulk_out == 0x[[:xdigit:]][[:xdigit:]] ]] ||
      { problem '--interface と2つのUSBエンドポイントをまとめて指定してください。'; return 1; }
    [[ $bulk_in == 0x8[1-9a-f] && $bulk_out == 0x0[1-9a-f] ]] ||
      { problem 'USBのINとOUTの方向、番号を確認してください。'; return 1; }
    at_interface=$(( 10#$at_interface ))
  fi
  if [[ -n $bus ]]; then bus=$(( 10#$bus )); address=$(( 10#$address )); fi
  if [[ $progress == auto && -t 2 && ${TERM:-} != dumb ]] && zmodload zsh/zselect 2>/dev/null; then
    live=1
  fi
}
# Use the same instant for the local calendar day and the RFC 3339 offset.
timestamp() {
  local instant=${1:-$EPOCHREALTIME} stamp fraction
  fraction=${instant#*.}
  [[ $instant == *.* ]] || fraction=000
  strftime -s stamp '%Y-%m-%dT%H:%M:%S%z' "${instant%%.*}" || return 1
  REPLY="${stamp[1,19]}.${fraction[1,3]}${stamp[20,22]}:${stamp[23,24]}"
}
cleanup() {
  clear_clock
  [[ -z $pending ]] || /bin/rm -f -- "$pending"
  if [[ -n $work ]]; then
    /bin/rm -f -- "$work"/{reply,show,stderr,communication.json,target,site}
    /bin/rmdir -- "$work"
  fi
}
trap cleanup EXIT
interrupted() {
  clear_clock
  if [[ -n $work ]]; then
    if [[ $mode == restart && $invoked_preset != restart-modem ]]; then
      print -u2
      cancel_restart
    elif [[ $mode == restart ]]; then
      event 停止 再起動手順 '再起動要求後の確認を中止しました。'
      detail 記録先 "$output_dir/collection-events.log"
      detail 対処 '再送せず、USBの状態を確認してください。'
    else
      event 停止 "$task" '操作を中止しました。保存済みの記録とログは残ります。'
      detail 記録先 "$output_dir"
    fi
  fi
  exit "$1"
}
trap 'interrupted 130' INT
trap 'interrupted 143' TERM HUP

# Check the actual definitions before any AT operation, including the approval category.
field() { /usr/bin/plutil -extract "$2" raw -expect "$3" -o - "$1" 2>/dev/null; }
review_matches_policy() {
  local f=$1 policy=$2 assessment confirm
  assessment=$(field "$f" execution_review.assessment string) || return 1
  confirm=$(field "$f" execution_review.confirmation_required bool) || return 1
  case "$policy:$assessment:$confirm" in
    read:known:false|restart:known:true|communication:known:true) return 0 ;;
    allow-unknown:unknown:true|allow-unknown:known:true|allow-unknown:known:false) return 0 ;;
    *) return 1 ;;
  esac
}
review() {
  local name=$1 cmd=$2 origin=$3 policy=${4:-read} f="$work/show"
  atctl preset show "$name" --preset-file "$preset_file" --json > "$f" &&
    [[ $(field "$f" operation.name string) == "$name" &&
       $(field "$f" operation.command string) == "$cmd" &&
       $(field "$f" operation.kind string) == preset &&
       $(field "$f" operation.definition.origin string) == "$origin" &&
       ( $origin == product || $(field "$f" operation.definition.path string) == "$preset_file" ) ]] &&
    review_matches_policy "$f" "$policy" ||
    { issue 定義の確認 "$name の定義または承認区分を照合できないため、送信を中止します。" "atctl preset show で定義を確認してください。プリセット $preset_file"; return 1; }
  commands_by_name[$name]=$cmd
  approvals[$name]=$policy
}
review_plan() {
  review modem-response AT product && review model AT+CGMM product || return 1
  case $mode in
    signals)
      review band-scan-config-quectel "$lte_config" file allow-unknown &&
      review network-scan-mode-quectel 'AT+QCFG="nwscanmode"' file &&
      review serving-cell-quectel 'AT+QENG="servingcell"' file &&
      review band-scan-lte-quectel "$lte_config,2" file allow-unknown &&
      review band-scan-rssi-on-quectel 'AT+QOPSCFG="displayrssi",1' file allow-unknown &&
      review band-scan-quectel AT+QOPS file allow-unknown || return 1
      if [[ -n $communication ]]; then
        if [[ $communication == DNS ]]; then
          review dns-cache-quectel 'AT+QICFG="dns/cache"' file allow-unknown || return 1
        fi
        prepare_communication
      fi ;;
    operators)
      review sim-pin-status 'AT+CPIN?' product && review iccid AT+QCCID file &&
      review available-operators 'AT+COPS=?' product ;;
    restart) review restart-modem 'AT+CFUN=1,1' product restart ;;
  esac
}

valid_port_path() {
  local port
  [[ $1 =~ '^[1-9][0-9]{0,2}(\.[1-9][0-9]{0,2}){0,6}$' ]] || return 1
  for port in ${(s:.:)1}; do
    (( port <= 255 )) || return 1
  done
}
list_usb_devices() {
  local listing line key='' maker='' product='' id_pair='' pattern port_path=''
  pattern='^EG25-G[[:space:]]+(0x[[:xdigit:]]{4}:0x[[:xdigit:]]{4})[[:space:]]+bus=([0-9]{1,3})[[:space:]]+address=([0-9]{1,3})[[:space:]]*$'
  usb_devices=()
  usb_ids=()
  usb_paths=()
  listing=$(atctl devices) ||
    { issue 機器の確認 'USBを列挙できません。' '接続許可とケーブルを確認してください。'; return 1; }
  # The unindented header and the following descriptors belong to one device.
  # The sentinel closes the final block even when no other header follows it.
  for line in "${(@f)listing}" end; do
    if [[ $line != [[:space:]]* ]]; then
      if [[ -n $key && ( $maker == Quectel || $maker == 'Quectel '* ) && $product == EG25-G ]]; then
        [[ -z ${usb_ids[$key]:-} ]] ||
          { issue 機器の確認 "USB番号 $key が重複しています。" "atctl devices で対象を確認してください。"; return 1; }
        usb_devices+=("$key")
        usb_ids[$key]=$id_pair
        usb_paths[$key]=$port_path
      fi
      key='' maker='' product='' port_path=''
      if [[ $line =~ $pattern ]]; then
        id_pair=$match[1]
        key="$match[2]:$match[3]"
      fi
    elif [[ -n $key && $line == '  port-path='* ]]; then
      [[ -z $port_path ]] && valid_port_path "${line#*=}" ||
        { issue 機器の確認 'USB接続経路を特定できません。' 'atctl devices で対象を確認してください。'; return 1; }
      port_path=${line#*=}
    elif [[ $line == '  manufacturer='* ]]; then maker=${line#*=}
    elif [[ $line == '  product='* ]]; then product=${line#*=}
    fi
  done
}
verify_port() {
  local descriptors line pattern found=0 iface=${at_interface:-2} ep_in='' ep_out='' port_path=''
  descriptors=$(atctl inspect --bus "$bus" --address "$address") ||
    { issue 機器の確認 'USB記述子を読めません。' 'Onyxの接続を確認してください。'; return 1; }
  [[ $descriptors == "Device: EG25-G $selected_usb_id bus=$bus address=$address"$'\n'* ]] ||
    { issue 機器の確認 '指定したUSB機器と照合できません。' 'atctl devices で対象を再確認してください。'; return 1; }
  pattern="^[[:space:]]*Descriptor-shape AT candidate: interface=$iface alt=0 bulk-in=(0x8[1-9a-f]) bulk-out=(0x0[1-9a-f])[[:space:]]*$"
  for line in "${(@f)descriptors}"; do
    if [[ $line == '  port-path='* ]]; then
      [[ -z $port_path && -n ${line#*=} ]] ||
        { issue 機器の確認 'USB接続経路を特定できません。' 'atctl inspect で対象を確認してください。'; return 1; }
      port_path=${line#*=}
      continue
    fi
    [[ $line =~ $pattern ]] || continue
    [[ -z $bulk_in || ( $bulk_in == $match[1] && $bulk_out == $match[2] ) ]] || continue
    ep_in=$match[1] ep_out=$match[2]
    (( ++found ))
  done
  [[ $port_path == "$selected_port_path" ]] ||
    { issue 機器の確認 'USB接続経路が一覧と異なります。' 'atctl devices で対象を再確認してください。'; return 1; }
  (( found == 1 )) || { issue 機器の確認 "ATポートを1組に特定できません。" "atctl inspect --bus $bus --address $address で確認してください。"; return 1; }
  at_interface=$iface bulk_in=$ep_in bulk_out=$ep_out
  usb=(--bus "$bus" --address "$address" --interface "$at_interface" --bulk-in "$bulk_in" --bulk-out "$bulk_out")
}
recheck_target() {
  local target="$bus:$address"
  list_usb_devices || return 1
  [[ ${usb_ids[$target]:-} == "$selected_usb_id" && ${usb_paths[$target]:-} == "$selected_port_path" ]] ||
    { issue 機器の確認 '選択したOnyxを確認できません。' '機器の差し替えとUSB接続を確認し、atctl devices で対象を確認してください。'; return 1; }
  verify_port
}
lock_device() {
  local device_lock="$tool_dir/.locks/usb-$bus-$address"
  /bin/mkdir -p "$tool_dir/.locks" && : >> "$device_lock" || { issue 機器の確認 "機器の使用状況を記録できません。" "$tool_dir の書き込み権限を確認してください。"; return 1; }
  # Keep both addresses locked until exit when a restart changes the address.
  zsystem flock -t 0 "$device_lock" || { issue 機器の確認 "このOnyx（$bus:$address）は別の処理で使用中です。" "完了を待ってください。"; return 1; }
}
select_device() {
  local previous=() selected="$bus" target
  if [[ -f $output_dir/.onyx-target ]]; then
    previous=(${(s: :)$(<"$output_dir/.onyx-target")})
    [[ ( $#previous == 5 || $#previous == 6 ) && $previous[1] == <0-255> && $previous[2] == <0-255> &&
       $previous[3] == <0-255> && $previous[4] == 0x8[1-9a-f] && $previous[5] == 0x0[1-9a-f] ]] ||
       { issue 記録先の確認 '記録先の .onyx-target が不正です。' '別の記録先を指定してください。'; return 1; }
    if (( $#previous == 6 )) && ! valid_port_path "$previous[6]"; then
      issue 記録先の確認 '記録先のUSB接続経路が不正です。' '別の記録先を指定してください。'
      return 1
    fi
  fi
  list_usb_devices || return 1
  if [[ -z $selected ]]; then
    if (( ! $#usb_devices )); then
      issue 機器の確認 'Quectel EG25-G が見つかりません。' 'USBの接続許可と atctl devices のメーカー・製品名を確認してください。'
      return 1
    elif (( $#usb_devices > 1 )); then
      issue 機器の確認 "Quectel EG25-G が $#usb_devices 台あります。" "atctl devices で対象を確認し、--bus 番号 --address 番号 を指定してください。候補（bus:address） ${(j:, :)usb_devices}"
      return 1
    fi
    bus=${usb_devices[1]%:*} address=${usb_devices[1]#*:}
    if (( $#previous )) && [[ "$bus:$address" != "$previous[1]:$previous[2]" ]]; then
      issue 機器の確認 "前回のUSB番号（$previous[1]:$previous[2]）と異なります。" "atctl devices で確認し、目的の機器なら --bus $bus --address $address を指定してください。"; return 1
    fi
    if (( $#previous == 6 )) && [[ ${usb_paths[$bus:$address]:-} != "$previous[6]" ]]; then
      issue 機器の確認 '前回と同じUSB接続経路を確認できません。' "atctl devices で確認し、目的の機器なら --bus $bus --address $address を指定してください。"
      return 1
    fi
  fi
  target="$bus:$address"
  selected_usb_id=${usb_ids[$target]:-}
  selected_port_path=${usb_paths[$target]:-}
  [[ -n $selected_usb_id ]] || { issue 機器の確認 '指定した番号のQuectel EG25-Gがありません。' 'atctl devices で再確認してください。'; return 1; }
  if (( $#previous )) && [[ -z $at_interface && $target == "$previous[1]:$previous[2]" ]]; then
    at_interface=$previous[3] bulk_in=$previous[4] bulk_out=$previous[5]
  fi
  lock_device && verify_port || return 1
  detailed_event "VID:PID=$selected_usb_id、interface=$at_interface、IN=$bulk_in OUT=$bulk_out" \
    確認済み 対象機器 "Quectel EG25-G（bus=$bus address=$address）" &&
    event 情報 記録先 "$output_dir"
}

begin_operation() {
  if start_session && identify_modem; then
    [[ $mode == restart ]] && return 0
    init_site && return 0
  fi
  case $mode in
    restart) event 停止 再起動手順 '再起動要求は未送信です。' error ;;
    operators) event 未実行 事業者一覧の取得 '事前確認で停止しました。' ;;
    signals) event 未実行 電波測定 '事前確認で停止しました。' ;;
  esac
  if [[ -n $work ]]; then detail 記録先 "$output_dir/collection-events.log"; fi
  return 1
}

start_session() {
  local os version awake_pid reason
  case $mode in
    signals) if [[ -n $interval ]]; then task=定期測定; else task=単発測定; fi ;;
    operators) task=事業者一覧の取得 ;;
    restart) task=モデムの再起動 ;;
  esac
  if (( ! $+commands[atctl] )); then
    issue "$task" 'atctl が見つかりません。' 'スクリプトと同じフォルダーの README-ja.md にある「Macとモデムを準備する」を確認してください。'
    return 1
  fi
  os=$(/usr/bin/sw_vers -productVersion) && [[ ${os%%.*} == <12-> ]] || { problem 'macOS 12以降の plutil が必要です。'; return 1; }
  [[ -r $preset_file ]] || { problem "プロジェクトのプリセットを読み込めません。配置を確認してください。$preset_file"; return 1; }
  [[ -x /usr/bin/caffeinate ]] || { problem '画面と本体のスリープを防止できません。/usr/bin/caffeinate を確認してください。'; return 1; }
  # Bind both assertions to this script, before opening any lock files.
  /usr/bin/caffeinate -di -w "$$" </dev/null &
  awake_pid=$!
  reason=$(/bin/mkdir -p -- "$output_dir" 2>&1) || {
    issue 記録先の準備 '記録フォルダーを作成できません。'
    detail 詳細 "$reason"
    detail 対処 '--output-dir に書き込み可能なフォルダーを指定してください。'
    return 1
  }
  output_dir=${output_dir:A}
  export XDG_STATE_HOME="$output_dir"
  : >> "$output_dir/.collection.lock" ||
    { issue 記録先の準備 '記録先を確保できません。' '記録先の書き込み権限を確認してください。'; return 1; }
  typeset -g lock_fd
  zsystem flock -t 0 -f lock_fd "$output_dir/.collection.lock" ||
    { problem "この記録先で別の収集が実行中です: $output_dir"; return 1; }
  work=$(/usr/bin/mktemp -d "$output_dir/.collect.XXXXXXXX") ||
    { issue 記録先の準備 '作業フォルダーを作成できません。' '記録先の空き容量と書き込み権限を確認してください。'; return 1; }
  export TMPDIR="$work"
  version=$(atctl --version) || { issue 実行環境の確認 'atctl のバージョンを確認できません。'; return 1; }
  run_id=$(/usr/bin/uuidgen) || return 1
  detailed_event "プリセット $preset_file" 準備中 "$task" "$version" && review_plan || return 1
  kill -0 "$awake_pid" 2>/dev/null ||
    { issue 実行環境の確認 'スリープ防止のための caffeinate が終了したため、USBの検出前に停止しました。'; return 1; }
  select_device
}
init_site() {
  local marker="$output_dir/.onyx-site" uuid
  if [[ ! -e $marker ]]; then
    /usr/bin/uuidgen > "$work/site" && /bin/ln "$work/site" "$marker" || return 1
  fi
  uuid=$(<"$marker")
  [[ $uuid =~ '^[a-fA-F0-9]{8}-[a-fA-F0-9]{4}-[a-fA-F0-9]{4}-[a-fA-F0-9]{4}-[a-fA-F0-9]{12}$' ]] || { issue 記録先の確認 '記録先の .onyx-site を読めません。' '別の記録先を指定してください。'; return 1; }
  site_json=$(printf '{"site_id":"%s","run_id":"%s","bus":%s,"address":%s,"interface":%s,"bulk_in":"%s","bulk_out":"%s"}' "$uuid" "$run_id" "$bus" "$address" "$at_interface" "$bulk_in" "$bulk_out" |
    /usr/bin/plutil -convert xml1 -o - - | /usr/bin/plutil -insert site_name -string "${output_dir:t}" -o - - | /usr/bin/plutil -convert json -o - -) || return 1
}

# Use the reviewed command, never unverified text from a reply or a preset ID.
preset_error() {
  local state=失敗
  [[ $1 == restart-modem || $1 == band-scan-quectel ]] && state=結果不明
  event "$state" "${action:-$task}" "${commands_by_name[$1]}" &&
    detail 状況 "$2" || return 1
  if [[ -n ${3:-} ]]; then detail 対処 "$3" || return 1; fi
  detail マスク済みログ "$output_dir/atctl/logs"
}

# Preserve the full JSON. Show atctl's notices as they arrive, separately from stdout.
invoke() {
  local preset=$1 timeout=$2 action=$3 context=${4:-} expected=${commands_by_name[$1]:-} count chunk line i actual kind first_line
  local -a flags rc
  local activity="${action}の応答"
  [[ -n $expected ]] || { issue 送信前の確認 '事前に照合していない操作を中止しました。'; return 1; }
  case ${approvals[$preset]} in
    allow-unknown) flags=(--yes --allow-unknown) ;;
    restart) [[ $mode == restart && ${restart_approved:-} == "$bus:$address" ]] || return 1
      restart_approved='' flags=(--yes) ;;
    read) flags=() ;;
    *) return 1 ;;
  esac
  # check_next_scan groups the matched replies after its short rechecks.
  if (( ! group_queries )); then
    event 実行中 "$action" "${context:+$context　}$expected" || return 1
  fi
  reply_lines=() at_result='' at_rc=0
  timestamp || return 1
  started=$REPLY
  invoked_preset=$preset
  atctl preset run "$preset" --preset-file "$preset_file" "${usb[@]}" --timeout "$timeout" --json "${flags[@]}" 2>&1 > "$work/reply" |
    watch_notices "$activity"
  rc=("${pipestatus[@]}")
  at_rc=$rc[1]
  timestamp || return 1
  finished=$REPLY
  (( rc[2] == 0 )) || { problem '診断ログに保存できません。空き容量とアクセス権を確認してください。'; return 1; }
  IFS= read -r first_line < "$work/reply" || :
  [[ ${first_line##[[:space:]]#} == '{'* ]] &&
    actual=$(/usr/bin/plutil -extract operation.command raw -expect string -o - "$work/reply" 2>/dev/null) &&
    [[ $actual == "$expected" ]] &&
    kind=$(/usr/bin/plutil -type status "$work/reply" 2>/dev/null) &&
    count=$(/usr/bin/plutil -extract lines raw -expect array -o - "$work/reply" 2>/dev/null) ||
    { preset_error "$preset" '応答JSONを照合できません' "終了コード $at_rc。送信結果は未確認です。"; return 1; }
  actual_command=$actual
  if (( group_queries )); then rechecked+=("$actual"); fi
  case $kind in
    string) at_result=$(field "$work/reply" status string) || return 1 ;;
    dictionary) at_result=error ;;
    *) preset_error "$preset" '実行状態を読めません'; return 1 ;;
  esac
  reply_lines=()
  for (( i=0; i<count; i++ )); do
    chunk=$(/usr/bin/plutil -extract "lines.$i" raw -expect string -o - "$work/reply") ||
      { preset_error "$preset" '応答行を読めません'; return 1; }
    chunk=${chunk//$'\r'/$'\n'}
    for line in "${(@f)chunk}"; do
      line=${${line##[[:space:]]#}%%[[:space:]]#}
      [[ -z $line || $line =~ $pdp_deact_pattern ]] || reply_lines+=("$line")
    done
  done
  if (( $#reply_lines )) && [[ $reply_lines[1] == "$expected" ]]; then reply_lines[1]=(); fi
  if (( at_rc != 0 )) && [[ $at_result == ok ]]; then
    preset_error "$preset" "終了コード $at_rc とJSONの状態が一致しません"; return 1
  fi
}
single_reply() {
  local row i
  for (( i=1; i <= $#reply_lines; ++i )); do
    row=$reply_lines[i]
    case $row in
      AT*) return 1 ;;
      OK|ERROR|'NO CARRIER'|'+CME ERROR:'*|'+CMS ERROR:'*) (( i == $#reply_lines )) || return 1 ;;
    esac
  done
  return 0
}
acknowledged() {
  single_reply || { preset_error "$1" '応答を1件のコマンドに照合できません'; return 1; }
  if (( at_rc != 0 || $#reply_lines == 0 )) || [[ $at_result != ok || ${reply_lines[-1]:-} != OK ]]; then
    preset_error "$1" "${2:-操作の完了を確認できません}" "${3:-}終了コード $at_rc。"
    return 1
  fi
}
check_query() {
  local preset=$1 action=$2 pattern=${3:-} cause=${4:-} recovery=${5:-}
  invoke "$preset" 30 "$action" && acknowledged "$preset" "$cause" "$recovery" || return 1
  if [[ -z $pattern ]]; then
    (( $#reply_lines == 1 )) && return 0
  elif (( $#reply_lines == 2 )); then
    [[ $reply_lines[1] =~ $pattern ]] && return 0
    preset_error "$preset" "$cause" "$recovery"
    return 1
  fi
  preset_error "$preset" '応答行を照合できません' "$recovery"
  return 1
}
save_target() {
  print -r -- "$bus $address $at_interface $bulk_in $bulk_out${selected_port_path:+ $selected_port_path}" > "$work/target" &&
    /bin/mv -f "$work/target" "$output_dir/.onyx-target" ||
    { issue 記録先の確認 'USB番号を保存できません。' '記録先の書き込み権限と空き容量を確認してください。'; return 1; }
}
identify_modem() {
  check_query modem-response 'モデム応答の確認' '' 'モデムの応答を確認できません' &&
    check_query model '機種の確認' '^(\+CGMM: *)?"?EG25(-G)?"?$' \
      '機種をEG25-Gと照合できません' 'Onyxの接続を確認してください。' || return 1
  save_target && event 確認済み モデム '応答正常・機種一致'
}

read_config() {
  check_query band-scan-config-quectel "走査範囲の${1:-確認}" \
    '^\+QOPSCFG: *"scancontrol", *[0-3], *0[xX][[:xdigit:]]+, *0[xX][[:xdigit:]]+, *0[xX][[:xdigit:]]+$' \
    '走査範囲を確認できません' || return 1
  local value=${reply_lines[1]:l}
  value=${value//[[:space:]]/}
  current_mask=''
  if [[ $value =~ '^\+qopscfg:"scancontrol",2,0x0+,(0x[0-9a-f]+),0x0+$' && $match[1] != 0x0## ]]; then
    current_mask=$match[1]
  fi
  return 0
}
check_idle() {
  check_query network-scan-mode-quectel "無線方式の${1:-確認}" '^\+QCFG: *"nwscanmode", *0$' \
    '無線方式が自動（0）であることを確認できません' '無線方式の設定を確認してください。' &&
  check_query serving-cell-quectel "待受状態の${1:-確認}" '^\+QENG: *"servingcell", *"NOCONN"(,|$)' \
    '待受状態を確認できません' '通信を終了し、登録が安定してから再開してください。'
}
prepare_lte() {
  local coverage=LTE
  read_config && check_idle || return 1
  if [[ $current_mask =~ '^0x0*7ffffdf3fff$' ]]; then
    event 確認済み 走査範囲 'LTE全バンドに設定済みです。変更はありません。' || return 1
  else
    check_query band-scan-lte-quectel 'LTE全バンドの設定' '' '走査範囲を設定できません' &&
      read_config 再確認 || return 1
    [[ -n $current_mask ]] || { preset_error band-scan-config-quectel 'LTEの走査範囲を確認できません'; return 1; }
    check_idle 再確認 || return 1
  fi
  check_query band-scan-rssi-on-quectel 'RSSI出力の設定' '' 'RSSI出力を設定できません' || return 1
  lte_mask=$current_mask
  [[ $lte_mask =~ '^0x0*7ffffdf3fff$' ]] && coverage=LTE全バンド
  detailed_event "scancontrol=2、LTE=$lte_mask、displayrssi=1" 確認済み 測定準備 "${coverage}・RSSI有効・待受中"
}
check_next_scan() {
  local -i group_queries=1
  local -a rechecked=()
  {
    recheck_target && read_config || return 1
    [[ -n $lte_mask && $current_mask == "$lte_mask" ]] ||
      { preset_error band-scan-config-quectel '走査範囲が開始時と異なります' '接続と設定を確認してください。'; return 1; }
    check_idle
  } always {
    show_commands "${rechecked[@]}" || return 1
  }
}

# Values interpolated below come from the clock, verified masks and a closed set of statuses.
publish() {
  local prefix=$1 state=${2:-} instant=$finished clock id
  [[ $prefix != lte-gap ]] || instant=$scheduled
  local day=${instant[1,10]} daily="$output_dir/${instant[1,10]}"
  /bin/mkdir -p -- "$daily" || return 1
  pending=$(/usr/bin/mktemp "$daily/.pending.XXXXXXXX") || return 1
  case $prefix in
    lte-gap)
      printf '{"context":%s,"scheduled_at":"%s","gap":"%s"}\n' "$site_json" "$scheduled" "$state" > "$pending" || return 1 ;;
    lte-scan)
      printf '{"context":%s,"scheduled_at":"%s","started_at":"%s","finished_at":"%s","scancontrol":2,"lte_mask":"%s","nwscanmode":0,"serving_state":"NOCONN","result":"%s","atctl":' "$site_json" "$scheduled" "$started" "$finished" "$lte_mask" "$state" > "$pending" || return 1 ;;
    operator-scan)
      printf '{"context":%s,"checked_at":"%s","atctl":' "$site_json" "$finished" > "$pending" || return 1 ;;
    *) return 1 ;;
  esac
  if [[ $prefix != lte-gap ]]; then
    /bin/cat "$work/reply" >> "$pending" && print -r -- '}' >> "$pending" || return 1
  fi
  # plutil -lint rejects valid JSON nulls in atctl output. Extract from the complete document.
  [[ $(field "$pending" context.run_id string) == "$run_id" ]] || return 1
  if [[ $prefix != lte-gap ]]; then
    [[ $(field "$pending" atctl.operation.command string) == "$actual_command" ]] || return 1
  fi
  id=$(/usr/bin/uuidgen) || return 1
  clock=${instant[12,19]}
  saved_file="$daily/$prefix-${day//-/}-${clock//:/}-${id:l}.json"
  /bin/ln "$pending" "$saved_file" || return 1
  /bin/rm -- "$pending" || return 1
  pending=''
}
