#!/bin/zsh -f
# Run the unmodified entry points. Only the real CLI's version and show
# subcommands are allowed across the boundary to the simulated modem.
set -eu
setopt pipefail
here=${0:A:h:h}
root=${here:h:h}
cli="$root/target/debug/atctl"
fail() { print -ru2 -- "FAIL: $*"; exit 1; }

# A private symlink named atctl invokes this script with the collector's arguments.
if [[ ${0:t} == atctl ]]; then
  out=$XDG_STATE_HOME
  [[ $out == "$TEST_DIR"/* ]] || fail "unexpected state directory"
  print -r -- "${1:-} ${2:-} ${3:-}" >> "$out/calls"
  case $1 in
    --version) exec "$cli" --version ;;
    devices)
      if [[ -f "$out/disconnect" ]]; then
        mv "$out/disconnect" "$out/disconnected"
        exit 0
      fi
      print -r -- 'EG25-G 0xaaaa:0xbbbb bus=8 address=7
  manufacturer=Quectel
  product=EG25-G'
      if [[ $scenario == multiple ]]; then
        print -r -- 'EG25-G 0xaaaa:0xbbbb bus=8 address=9
  manufacturer=Quectel
  product=EG25-G'
      fi
      exit 0 ;;
    inspect)
      [[ "$*" == 'inspect --bus 8 --address 7' ]] || fail "wrong device"
      print -r -- 'Device: EG25-G 0xaaaa:0xbbbb bus=8 address=7
  Descriptor-shape AT candidate: interface=2 alt=0 bulk-in=0x84 bulk-out=0x03'
      exit 0 ;;
    preset)   file="$root/examples/presets/quectel.toml" ;;
    sequence) file="$root/examples/sequences/soracom.toml" ;;
    *) fail "unexpected operation $1" ;;
  esac
  name=$3
  [[ $4 == "--$1-file" && $5 == "$file" ]] || fail "unexpected definition: $*"
  if [[ $2 == show ]]; then
    [[ $# == 6 && $6 == --json ]] || fail "unexpected show arguments"
    # No forwarding of arbitrary arguments, in particular no run/devices/inspect.
    "$cli" "$1" show "$name" "$4" "$file" --json > "$out/$name.show"
    if [[ $scenario == mismatch && $name == band-scan-rssi-on-quectel ]]; then
      plutil -replace operation.command -string AT -o - "$out/$name.show"
    else
      cat "$out/$name.show"
    fi
    exit 0
  fi
  [[ $2 == run && -s "$out/$name.show" && " $* " == *' --json '* ]] || fail "unexpected run"
  [[ "$*" == *'--bus 8 --address 7 --interface 2 --bulk-in 0x84 --bulk-out 0x03'* ]] || fail "USB target"
  print -r -- "$name" >> "$out/executed"
  if [[ $1 == sequence ]]; then
    [[ " $* " == *' --yes '* ]] || fail 'missing approval'
    "$TEST_NODE" -e '
      const fs = require("node:fs");
      const {operation} = JSON.parse(fs.readFileSync(process.argv[1]));
      const args = process.argv.slice(2);
      if (operation.name === "soracom-unified-endpoint-tcp-send-check") {
        const {scenario, XDG_STATE_HOME: dir} = process.env;
        const assert = require("node:assert/strict");
        const seq = fs.readFileSync(dir + "/executed", "utf8").split("\n").filter(n => n === operation.name).length;
        const body = JSON.stringify({atctl_lte_seq:seq});
        const bytes = Buffer.byteLength(body);
        assert.deepEqual(args.filter(a => a === "--param"), ["--param"]);
        assert.equal(args[args.indexOf("--param") + 1], "payload=" + body);
        assert(!args.includes("--allow-unknown") && !args.includes("--no-mask"));
        fs.appendFileSync(dir + "/tcp-sends", body + "\n");
        const steps = ["activate-context", "open-socket", "start-payload-send", "write-payload",
          "query-send-ack", "read-buffer", "close-socket"].map(id => ({id, status:"ok"}));
        const command = (at, ...lines) => ["Command:", "> " + at, "", "Modem response:", at, ...lines, ""];
        const transcript = [
          ...command("AT+QIACT?", "OK"),
          ...command("AT+QIOPEN=1,0,\"TCP\",\"unified.soracom.io\",23080,0,0", "OK", "+QIOPEN: 0,0"),
          ...command("AT+QISEND=0," + bytes, "> "),
          "Payload:", "> payload ****", "", "Modem response:", "****", scenario === "tcp-misplaced" ? "" : "SEND OK", "",
          ...command("AT+QISEND=0,0", "+QISEND: " + bytes + ",0," + bytes, "OK"),
          "Analysis:", "+QISEND: " + bytes + "," + bytes + ",0", ""
        ];
        if (scenario === "tcp-misplaced") {
          transcript.push(...command("AT+QISEND=0,0", "SEND OK", "+QISEND: " + bytes + "," + bytes + ",0", "OK"));
        } else if (scenario !== "tcp-unacked") {
          transcript.push(...command("AT+QISEND=0,0", "+QIURC: \"recv\",0", "+QISEND: " + bytes + "," + bytes + ",0", "OK"));
        }
        transcript.push(...command("AT+QIRD=0,1500", "+QIRD: 42", "<masked qird data>", "OK"),
          ...command("AT+QICLOSE=0", "OK"));
        if (scenario === "tcp-close") steps.at(-1).status = "error";
        console.log(JSON.stringify({operation, status:"ok", masked:true, steps, transcript:transcript.join("\n")}));
        process.exit(0);
      }
      if (args.includes("--param")) throw Error("unexpected payload parameter");
      const replies = {
        "soracom-ping-check": ["AT+QPING=1,\"pong.soracom.io\",4,4", "+QPING: 0,4,4,0,1,3,2"],
        "soracom-ntp-check": ["AT+QNTP=1,\"100.127.0.123\",123,0", "+QNTP: 0,\"2026/01/15,09:00:00+36\""],
        "soracom-dns-check": ["AT+QIDNSGIP=1,\"ntp.soracom.io\"", "+QIURC: \"dnsgip\",0,2,120",
                               "+QIURC: \"dnsgip\",\"192.0.2.1\"", "+QIURC: \"dnsgip\",\"192.0.2.2\""]
      };
      const [command, ...lines] = replies[operation.name];
      if (process.env.scenario === "incomplete") lines.pop();
      const activate = process.env.scenario === "activate";
      const transcript = ["Command:", "> AT+QIACT?", "", "Modem response:", "OK", "",
        ...(activate ? ["Command:", "> AT+QIACT=1", "", "Modem response:", "OK", ""] : []),
        "Analysis:", "AT+QIACT=1 was " + (activate ? "" : "not ") + "sent.", "",
        "Command:", "> " + command, "", "Modem response:", "OK", ...lines,
        "+QIURC: \"pdpdeact\",1", "", "Analysis:", "> AT+QICLOSE=0", "",
        "Notes:", "> AT+QIACT=9"].join("\n");
      console.log(JSON.stringify({operation, masked:process.env.scenario !== "unmasked",
        status:"ok", steps:[{status:"ok"},{status:"ok"}], transcript}));
    ' "$out/$name.show" "${@:6}"
    exit 0
  fi

  # Reuse the public synthetic responses for both the shell and viewer.
  case $name in
    band-scan-quectel|available-operators)
      sample=lte-scan-01
      if [[ $name == available-operators ]]; then
        sample=operator-scan-01
      elif [[ -f "$out/scanned" ]]; then
        sample=lte-scan-02
      fi
      touch "$out/scanned"
      "$TEST_NODE" -e '
        const {atctl} = require(process.argv[1]);
        const scenario = process.env.scenario;
        if (scenario === "scan-timeout" || scenario === "tty-color-timeout") {
          atctl.status = "timeout";
          atctl.lines = ["AT+QOPS"];
        } else if (scenario === "scan-error") {
          atctl.status = "error";
          atctl.lines = ["AT+QOPS", "ERROR"];
        } else if (scenario === "empty" || scenario === "tty-color-empty" ||
                   (scenario === "recover" && process.argv[1].endsWith("-01.json"))) {
          atctl.lines = ["AT+QOPS", "OK"];
        }
        if (scenario === "legacy") atctl.lines[2] = atctl.lines[2].replace(",-59,0", ",0");
        atctl.lines.splice(1, 0, "+QIURC: \"pdpdeact\",1");
        atctl.response = atctl.lines.join("\r\n") + "\r\n";
        if (scenario === "lines") atctl.lines.splice(2, 0, process.env.traffic);
        if (scenario === "response") atctl.response += process.env.traffic + "\r\n";
        console.log(JSON.stringify(atctl));
      ' "$here/sample-data/$sample.json"
      exit 0 ;;
    modem-response) body='+QIURC: "pdpdeact",1' ;;
    model) body=EG25-G ;;
    network-scan-mode-quectel)
      body='+QCFG: "nwscanmode",0'
      if [[ $scenario == recheck && -f $out/scanned ]]; then body='+QCFG: "nwscanmode",3'; fi ;;
    serving-cell-quectel)
      body='+QENG: "servingcell","NOCONN","LTE"'
      if [[ $scenario == busy ]]; then body='+QENG: "servingcell","CONNECT","LTE"'; fi ;;
    sim-pin-status)
      body='+CPIN: READY'
      if [[ $scenario == locked ]]; then body='+CPIN: SIM PIN'; fi ;;
    iccid) body='+QCCID: 000000000000********' ;;
    dns-cache-quectel) body='+QICFG: "dns/cache",1' ;;
    band-scan-config-quectel)
      body='+QOPSCFG: "scancontrol",2,0x0,0x7ffffdf3fff,0x0'
      if [[ $scenario == configure && ! -f "$out/configured" ]]; then
        body='+QOPSCFG: "scancontrol",3,0x0,0x7ffffdf3fff,0x0'
      fi ;;
    band-scan-lte-quectel) touch "$out/configured"; body='' ;;
    band-scan-rssi-on-quectel)
      [[ " $* " == *' --yes --allow-unknown '* ]] || fail 'RSSI approval'
      body='' ;;
    restart-modem)
      [[ " $* " == *' --yes '* ]] || fail 'restart approval'
      touch "$out/disconnect"; body='' ;;
    *) fail "unexpected preset $name" ;;
  esac
  cmd=$(plutil -extract operation.command raw -o - "$out/$name.show")
  end=OK
  if [[ $scenario == rssi-error && $name == band-scan-rssi-on-quectel ]]; then end=ERROR; fi
  # The mock's commands and replies are fixed single-line ASCII strings.
  printf '{"operation":{"command":"%s"},"status":"ok","lines":["%s","%s","%s"]}\n' \
    "${cmd//\"/\\\"}" "${cmd//\"/\\\"}" "${body//\"/\\\"}" "$end"
  exit 0
fi

[[ -x $cli ]] || fail 'Build the local CLI with cargo build --locked first.'
export TEST_NODE=$(command -v node)
[[ -x $TEST_NODE ]] || fail 'Node.js is required for the offline tests.'
export TEST_DIR=$(mktemp -d "${TMPDIR:-$root/target}/lte-check.XXXXXXXX")
[[ -d $TEST_DIR && ${TEST_DIR:t} == lte-check.* ]] || fail 'Test directory'
trap 'rm -rf -- "$TEST_DIR"' EXIT
mkdir "$TEST_DIR/bin"
ln -s "${0:A}" "$TEST_DIR/bin/atctl"
export PATH="$TEST_DIR/bin:/usr/bin:/bin" NO_COLOR=1 TERM=dumb TMPDIR="$TEST_DIR"
[[ $(command -v atctl) == "$TEST_DIR/bin/atctl" ]] || fail 'CLI isolation'
cd "$TEST_DIR"
zmodload zsh/zpty
integer cases=0
run_case() {
  local expected=$1 app=$2
  export scenario=$3
  shift 3
  (( ++cases ))
  out="$TEST_DIR/case $cases"
  local -a args=("$here/$app" --output-dir "$out" --progress plain "$@")
  local rc=0
  if [[ $scenario == tty-* ]]; then
    args=("$here/$app" --output-dir "$out" "$@")
    zpty progress 'export TERM=xterm-256color; stty cols 42; if [[ $scenario == tty-color* ]]; then unset NO_COLOR; fi; "${args[@]}" || rc=$?; print -r -- "$rc" > "$TEST_DIR/exit-$cases"'
    zpty -r progress > "$TEST_DIR/console"
    zpty -d progress
    rc=$(<"$TEST_DIR/exit-$cases")
  elif [[ $scenario == accept || $scenario == cancel ]]; then
    local answer=''
    [[ $scenario != accept ]] || answer=yes
    # Keep a terminal open through the confirmation, including an empty Return.
    zpty restart '"${args[@]}" || rc=$?; print -r -- "$rc" > "$TEST_DIR/exit-$cases"'
    zpty -wn restart "$answer"$'\n'
    zpty -r restart > "$TEST_DIR/console"
    zpty -d restart
    rc=$(<"$TEST_DIR/exit-$cases")
  else
    "${args[@]}" </dev/null > "$TEST_DIR/console" 2>&1 || rc=$?
  fi
  if (( rc != expected )); then
    cat "$TEST_DIR/console" >&2
    fail "$app $scenario exit $rc, expected $expected"
  fi
  records=("$out"/*/*.json(N))
  executed=()
  if [[ -f $out/executed ]]; then executed=("${(@f)$(<"$out/executed")}"); fi
  if (( expected == 2 )); then [[ ! -d $out ]] || fail 'created output for invalid arguments'; fi
  if [[ -f $out/collection-events.log ]]; then
    if grep -Eq $'\033|\r|残り時間|経過 [0-9]{2}:|あと [0-9]{2}:' "$out/collection-events.log"; then
      fail 'terminal styling or redraw in the log'
    fi
    if grep -Eq '000000000000\*|atctl_lte_seq|<masked qird data>|^Payload:|^Analysis:|^Modem response:' \
        "$out/collection-events.log" "$TEST_DIR/console"; then
      fail 'identifier, payload or transcript leaked into progress'
    fi
  fi
  if (( $#records )); then
    if grep -Ei 'QPING|QNTP|QIDNSGIP|dnsgip|QIACT|dns/cache|QI(OPEN|SEND|RD|CLOSE)|SEND (OK|FAIL)|recv|closed|atctl_lte_seq|u001b|使用コマンド|測定準備完了|走査します|電波測定成功' "${records[@]}"; then
      fail 'communication or terminal codes leaked into measurements'
    fi
    if grep -q $'\033' "$out/collection-events.log" "${records[@]}"; then fail 'terminal codes in files'; fi
  fi
}
expect_count() {
  local item
  integer n=0
  for item in "${executed[@]}"; do
    if [[ $item == $1 ]]; then (( ++n )); fi
  done
  (( n == $2 )) || fail "$scenario expected $2 $1 calls, got $n"
}
expect_field() {
  [[ $(plutil -extract "$2" raw -o - "$records[$1]") == "$3" ]] || fail "$scenario $2 expected $3"
}
expect_display() {
  local needle file
  for file in "$TEST_DIR/console" "$out/collection-events.log"; do
    for needle in "$@"; do
      grep -Fq -- "$needle" "$file" || { cat "$file" >&2; fail "$scenario missing $needle in ${file:t}"; }
    done
  done
}
reject_display() {
  local needle
  for needle in "$@"; do
    if grep -Fq -- "$needle" "$TEST_DIR/console" "$out/collection-events.log"; then
      fail "$scenario unexpected $needle"
    fi
  done
}
# Derive expectations from the real CLI's reviewed commands in execution
# order, independently of the human-readable message definitions.
expect_preset_output() {
  local name command_text file remainder
  for file in "$TEST_DIR/console" "$out/collection-events.log"; do
    remainder=$(<"$file")
    for name in "${executed[@]}"; do
      command_text=$(plutil -extract operation.command raw -o - "$out/$name.show")
      [[ $remainder == *"（$command_text）"* ]] || fail "$scenario missing $command_text in ${file:t}"
      remainder=${remainder#*"（$command_text）"}
    done
  done
}
scan=record-lte-signals
rss=band-scan-rssi-on-quectel
tcp=soracom-unified-endpoint-tcp-send-check
for app in "$scan" record-operator-list restart-modem; do
  help=$("$here/$app" --help)
  for word in 'ATコマンド' 'collection-events.log' 'atctl/logs/' '--progress plain' 'NO_COLOR=1'; do
    [[ $help == *"$word"* ]] || fail "$app --help missing $word"
  done
done
for method in ping ntp dns tcp; do
  run_case 2 "$scan" invalid --interval-seconds 5 --duration-seconds 10 --$method-interval-seconds 0
  run_case 2 "$scan" invalid --$method-interval-seconds 3
  run_case 2 "$scan" invalid --interval-seconds 5 --duration-seconds 10 --$method-interval-seconds 2 --tcp-interval-seconds 3
done
run_case 2 "$scan" invalid --interval-seconds 5 --duration-seconds 10 --tcp-interval-seconds 1.5
run_case 2 restart-modem invalid --tcp-interval-seconds 5
run_case 2 record-operator-list invalid --tcp-interval-seconds 5
run_case 2 "$scan" invalid --interval-seconds 5 --duration-seconds 10 --dns-interval-seconds 2 --ntp-interval-seconds 3
run_case 2 "$scan" invalid --stop-after-empty 0 --interval-seconds 5 --duration-seconds 10
run_case 1 "$scan" multiple
(( ! $#executed )) || fail 'ambiguous device selected'
run_case 0 "$scan" multiple --bus 8 --address 7
expect_count "$rss" 1
expect_count band-scan-lte-quectel 0
expect_field 1 result ok
expect_preset_output
expect_display '走査範囲は4G全バンドに設定済みです。変更はありません。' '4GセルのRSSI出力を有効にします（AT+QOPSCFG="displayrssi",1）。'
reject_display 'AT+QOPSCFG="scancontrol",2' '次の測定' '測定予定' '次のTCP'
run_case 1 "$scan" mismatch
(( ! $#executed )) || fail 'did not reject altered definition'
run_case 1 "$scan" rssi-error
expect_count band-scan-quectel 0
expect_display 'RSSI出力を設定できません（AT+QOPSCFG="displayrssi",1）。' '測定を開始せずに終了しました' 'マスク済みログ'
reject_display '測定準備完了' '4Gセルを走査します'
run_case 1 "$scan" busy
expect_display '待受状態を確認できません（AT+QENG="servingcell"）。' '登録が安定してから再開してください'
expect_count "$rss" 0
reject_display 'displayrssi' '4Gセルを走査します'
run_case 0 "$scan" configure
expect_count band-scan-lte-quectel 1
expect_count "$rss" 1
expect_count band-scan-quectel 1
expect_field 1 atctl.operation.command AT+QOPS
expect_preset_output
expect_display '走査範囲を4G全バンドに設定します（AT+QOPSCFG="scancontrol",2）。' \
  '走査範囲を再確認します' '電波測定成功' '保存先'
reject_display '変更はありません' '使用コマンド'
grep -q 'RSSI 4/4' "$out/collection-events.log"
run_case 0 "$scan" legacy
grep -q 'RSSI 3/4' "$out/collection-events.log"
run_case 0 record-operator-list list
expect_preset_output
expect_display 'SIMの準備状態を確認します（AT+CPIN?）。' 'SIMの識別情報を確認します（AT+QCCID）。' \
  '事業者一覧を照会します（AT+COPS=?）。' '事業者一覧の取得成功'
expect_count "$rss" 0
expect_count available-operators 1
expect_field 1 atctl.operation.command 'AT+COPS=?'
grep -q '通信方式別 2 行' "$out/collection-events.log"
run_case 1 record-operator-list locked
expect_display 'SIMの準備完了を確認できません（AT+CPIN?）。' '事業者一覧の照会は実行していません'
reject_display 'AT+QCCID' 'AT+COPS=?'
expect_count available-operators 0
print 'PASS arguments, USB selection, definition checks, LTE setup, RSSI and operator list'

run_case 1 restart-modem cancel
expect_count restart-modem 0
expect_display '再起動予定（AT+CFUN=1,1）' '再起動要求は未送信です'
reject_display '再起動を要求します' '再起動要求の受付を確認しました'
grep -Fq '[y/N]' "$TEST_DIR/console"
run_case 0 restart-modem accept
expect_count restart-modem 1
expect_count band-scan-quectel 0
expect_count "$rss" 0
grep -q 'USBで再検出' "$out/collection-events.log"
expect_display '再起動を要求します（AT+CFUN=1,1）。' '再起動要求の受付を確認しました' 'LTEの復帰は未確認'
print 'PASS restart cancellation and confirmation with simulated USB disconnect/reconnect'

for traffic in '+QPING: 0,4,4,0,1,3,2' '+QNTP: 0,"2026/01/15,09:00:00+36"' '+QIURC: "dnsgip",0,2,120' \
    '+QIOPEN: 0,0' 'SEND OK' '+QISEND: 19,19,0' '+QIRD: 42' '+QIURC: "recv",0' 'AT+QICLOSE=0' '{"atctl_lte_seq":1}'; do
  export traffic
  for field in lines response; do
    run_case 1 "$scan" "$field"
    (( $#records == 1 )) || fail "unexpected files after mixed $field"
    expect_field 1 gap unverified
    expect_display '結果不明（AT+QOPS）' '通信の応答が混在'
    reject_display '電波測定成功'
  done
done
run_case 1 "$scan" empty --interval-seconds 10 --duration-seconds 12 --ping-interval-seconds 8
expect_count band-scan-quectel 1
expect_count restart-modem 0
expect_count soracom-ping-check 0
expect_field 1 result no_cells
expect_display '欠測（AT+QOPS）' '欠測を記録しました' '停止条件の1回' '欠測 1 回'
reject_display 'PINGを実行します'
print 'PASS response isolation and stop on empty scan'

run_case 1 "$scan" recover --interval-seconds 5 --duration-seconds 8 --stop-after-empty 2
expect_count band-scan-quectel 2
expect_field 1 result no_cells
expect_field 2 result ok
expect_display '測定を継続します' '使用コマンド　AT+QOPSCFG="scancontrol"　AT+QCFG="nwscanmode"　AT+QENG="servingcell"' '測定 2/2'
[[ " $executed[*] " != *soracom-* ]] || fail 'unexpected communication'
for method in ping ntp dns tcp; do
  seconds=8 name="soracom-$method-check" count=1
  if [[ $method == tcp ]]; then seconds=5 name=$tcp count=2; fi
  run_case 0 "$scan" "$method" --interval-seconds 10 --duration-seconds 14 --$method-interval-seconds "$seconds"
  expect_count band-scan-quectel 2
  expect_count "$rss" 1
  expect_count "$name" "$count"
  expect_field 1 result ok
  expect_field 2 result ok
  grep -q "${(U)method}通信　実行 $count 回　成功 $count 回" "$out/collection-events.log"
  reject_display 'AT+QIACT=1' 'AT+QIACT=9'
  case $method in
    ping) expect_display 'PINGを実行します' '使用コマンド　AT+QIACT?　AT+QPING' 'PING疎通成功' ;;
    ntp)  expect_display 'NTPで時刻を取得します' '使用コマンド　AT+QIACT?　AT+QNTP' 'NTP取得成功' ;;
    dns)  expect_display 'DNSキャッシュ設定を確認します（AT+QICFG="dns/cache"）。' '使用コマンド　AT+QIACT?　AT+QIDNSGIP' 'DNS名前解決成功' ;;
    tcp)  expect_display 'TCP通信を開始します' '使用コマンド　AT+QIACT?　AT+QIOPEN　AT+QISEND　AT+QIRD　AT+QICLOSE' ;;
  esac
  if [[ $method != tcp ]]; then reject_display 'AT+QICLOSE'; fi
  if [[ $method == dns ]]; then
    expect_count dns-cache-quectel 1
    grep -q 'アドレス 2 件' "$out/collection-events.log"
  elif [[ $method == tcp ]]; then
    [[ $(<"$out/tcp-sends") == $'{"atctl_lte_seq":1}\n{"atctl_lte_seq":2}' ]] || fail 'TCP sequence numbers'
    [[ "${(j: :)executed}" == *"band-scan-quectel $tcp "*"band-scan-quectel $tcp" ]] || fail 'scan must win the TCP tie'
    grep -q 'TCP確認応答を受信しました　送信番号 2　19 バイト' "$out/collection-events.log"
    grep -q '次のTCP' "$out/collection-events.log"
  else
    [[ ! -e $out/tcp-sends ]] || fail 'unexpected TCP send'
  fi
  print -r -- "PASS two scans with $method between them"
  # Read this site's list after measurement, just as in the user guide.
  "$here/record-operator-list" --output-dir "$out" --progress plain </dev/null > "$TEST_DIR/console" 2>&1 ||
    { cat "$TEST_DIR/console" >&2; fail "operator list after $method"; }
  "$TEST_NODE" "$here/tests/check-viewer.mjs" "${records[@]}" "$out"/*/operator-scan-*.json
done
run_case 0 "$scan" tcp-end --interval-seconds 10 --duration-seconds 5 --tcp-interval-seconds 5
expect_count band-scan-quectel 1
expect_count "$tcp" 0
grep -q '期間内にTCPの送信予定はありません' "$out/collection-events.log"
for scenario in tcp-unacked tcp-close tcp-misplaced; do
  run_case 1 "$scan" "$scenario" --interval-seconds 10 --duration-seconds 14 --tcp-interval-seconds 5
  expect_count band-scan-quectel 1
  expect_count "$tcp" 1
  [[ $(<"$out/tcp-sends") == '{"atctl_lte_seq":1}' ]] || fail 'TCP counter did not restart at 1'
  grep -q 'TCP通信　実行 1 回　成功 0 回　失敗 1 回' "$out/collection-events.log"
  grep -q '後続の走査・通信を停止' "$out/collection-events.log"
  expect_display '記録上のコマンド（完了未確認）' 'AT+QISEND'
  reject_display 'TCP確認応答を受信しました' '使用コマンド　AT+QIACT?'
done
print 'PASS TCP numbering, end time, incomplete ACK, misplaced SEND OK and failed close'
run_case 1 "$scan" incomplete --interval-seconds 10 --duration-seconds 14 --dns-interval-seconds 8
expect_count band-scan-quectel 1
grep -q '後続の走査・通信を停止' "$out/collection-events.log"
expect_display '記録上のコマンド（完了未確認）' 'AT+QIDNSGIP'
run_case 0 "$scan" activate --interval-seconds 10 --duration-seconds 6 --ntp-interval-seconds 4
expect_display '使用コマンド　AT+QIACT?　AT+QIACT=1　AT+QNTP'
reject_display 'AT+QIACT=9' 'AT+QICLOSE'
run_case 1 "$scan" recheck --interval-seconds 4 --duration-seconds 5
expect_count serving-cell-quectel 1
expect_count band-scan-quectel 1
gaps=("$out"/*/lte-gap-*.json(N))
scans=("$out"/*/lte-scan-*.json(N))
(( $#gaps == 1 && $#scans == 1 )) || fail 'expected one scan and one skipped slot'
[[ $(plutil -extract gap raw -o - "$gaps[1]") == conditions ]] || fail 'wrong skipped slot'
[[ $(plutil -extract result raw -o - "$scans[1]") == ok ]] || fail 'first scan failed'
expect_display '使用コマンド　AT+QOPSCFG="scancontrol"　AT+QCFG="nwscanmode"' '未実行 1 回' '4Gセルの走査は実行していません'
reject_display '使用コマンド　AT+QOPSCFG="scancontrol"　AT+QCFG="nwscanmode"　AT+QENG' '測定 2/2　4Gセルを走査します'
run_case 1 "$scan" scan-error --interval-seconds 60 --duration-seconds 120
expect_field 1 result error
expect_display '1分間隔' '測定に失敗しました（AT+QOPS）' '失敗 1 回' '結果不明 0 回'
run_case 1 "$scan" scan-timeout
expect_field 1 result timeout
expect_display '測定がタイムアウトしました（AT+QOPS）'
export traffic='SEND OK'
run_case 1 "$scan" response --interval-seconds 30 --duration-seconds 60
expect_display '結果不明 1 回' '失敗 0 回' '停止後の残り 2 回'
run_case 1 "$scan" unmasked --interval-seconds 10 --duration-seconds 6 --ntp-interval-seconds 4
expect_display 'NTPの結果を確認できません'
reject_display 'AT+QIACT' 'AT+QNTP' 'NTP取得成功'
run_case 0 "$scan" tty-color
grep -Fq $'\033[32m電波測定成功' "$TEST_DIR/console" || fail 'TTY color'
run_case 1 "$scan" tty-color-empty
grep -Fq $'\033[33m欠測（AT+QOPS）' "$TEST_DIR/console" || fail 'TTY missing data'
run_case 1 "$scan" tty-color-timeout
grep -Fq $'\033[31m測定がタイムアウトしました（AT+QOPS）' "$TEST_DIR/console" || fail 'TTY error'
run_case 0 "$scan" tty-plain --progress plain --interval-seconds 4 --duration-seconds 5
expect_display '電波測定成功' '次の測定' '終了予定'
reject_display 'あと ' '経過 ' $'\033'
run_case 0 "$scan" tty-no-color --interval-seconds 4 --duration-seconds 5
expect_display '電波測定成功' '次の測定' 'AT+QENG="servingcell"'
reject_display $'\033'
grep -Fq 'あと ' "$TEST_DIR/console" || fail 'TTY countdown'
grep -Fq '使用コマンド　AT+QOPSCFG="scancontrol"　AT+QCFG="nwscanmode"　AT+QENG="servingcell"' \
  "$out/collection-events.log" || fail 'narrow TTY wrapped the log'
print 'PASS command display, branches, incomplete checks, failures and narrow TTY with and without color'
print -r -- "PASS $cases offline collection cases"
