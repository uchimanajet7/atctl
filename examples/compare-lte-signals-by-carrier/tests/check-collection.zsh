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
  bus=8 address=7 port_path=2.11.3 endpoint=0x84
  if [[ $scenario == usb-* || $scenario == tty-color-usb || $scenario == uncertain-usb ]]; then
    bus=1 address=4
    if [[ -f $out/disconnected ]]; then
      address=3
      case $scenario in
        usb-moved) port_path=1.11.3 ;;
        usb-reused) address=4 port_path=1.11.3 ;;
        usb-lost) port_path='' ;;
        usb-invalid) port_path=2.0.3 ;;
        usb-endpoint) endpoint=0x85 ;;
        usb-swapped) [[ ! -e "$out/inspected" ]] || port_path=2.11.4 ;;
        usb-inspect) [[ $1 != inspect ]] || port_path=2.11.4 ;;
      esac
    fi
    if [[ $scenario == usb-no-path ]]; then port_path=''; fi
  elif [[ $scenario == accept || $scenario == legacy-target ]]; then
    port_path=''
  elif [[ $scenario == path-recheck && -f $out/scanned ]]; then
    port_path=2.11.4
  fi
  device() {
    print -r -- "EG25-G ${4:-0xaaaa:0xbbbb} bus=${3:-$bus} address=$1"
    print -r -- '  class=ef/02/01 configurations=1'
    if [[ -n $2 ]]; then print -r -- "  port-path=$2"; fi
    print -r -- '  manufacturer=Quectel
  product=EG25-G'
  }
  case $1 in
    --version) exec "$cli" --version ;;
    devices)
      if [[ -f "$out/disconnect" ]]; then
        mv "$out/disconnect" "$out/disconnected"
        exit 0
      fi
      device "$address" "$port_path"
      if [[ $scenario == multiple || $scenario == usb-existing ]]; then
        device 9 1.11.3
      elif [[ -f $out/disconnected ]]; then
        case $scenario in
          usb-ambiguous) device 9 "$port_path" ;;
          usb-other)
            device 9 2.11.4
            device 3 "$port_path" 2
            device 5 "$port_path" 1 0xaaaa:0xcccc ;;
        esac
      fi
      exit 0 ;;
    inspect)
      [[ "$*" == "inspect --bus $bus --address $address" ]] || fail "wrong device"
      if [[ -f $out/disconnected ]]; then touch "$out/inspected"; fi
      print -r -- "Device: EG25-G 0xaaaa:0xbbbb bus=$bus address=$address"
      print -r -- '  class=ef/02/01 configurations=1'
      if [[ -n $port_path ]]; then print -r -- "  port-path=$port_path"; fi
      print -r -- "  Descriptor-shape AT candidate: interface=2 alt=0 bulk-in=$endpoint bulk-out=0x03"
      exit 0 ;;
    preset)   file="$TEST_DIR/examples/presets/quectel.toml" ;;
    sequence) file="$TEST_DIR/examples/sequences/soracom.toml" ;;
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
  [[ "$*" == *"--bus $bus --address $address --interface 2 --bulk-in 0x84 --bulk-out 0x03"* ]] || fail "USB target"
  [[ " $* " != *' --no-mask '* ]] || fail 'unexpected unmasked request'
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
      const lost = process.env.scenario === "ping-lost";
      if (lost) lines[0] = "+QPING: 0,4,0,4,0,0,0";
      const activate = process.env.scenario === "activate";
      const failedRequest = process.env.scenario === "ntp-error";
      const transcript = ["Command:", "> AT+QIACT?", "", "Modem response:", "OK", "",
        ...(activate ? ["Command:", "> AT+QIACT=1", "", "Modem response:", "OK", ""] : []),
        "Analysis:", "AT+QIACT=1 was " + (activate ? "" : "not ") + "sent.", "",
        "Command:", "> " + command, "", "Modem response:", ...(failedRequest ? ["ERROR"] : ["OK", ...lines]),
        "+QIURC: \"pdpdeact\",1", "", "Analysis:", "> AT+QICLOSE=0", "",
        "Notes:", "> AT+QIACT=9"].join("\n");
      const failed = lost || failedRequest;
      const status = failed ? "error" : "ok";
      console.log(JSON.stringify({operation, masked:process.env.scenario !== "unmasked",
        status, steps:[{status:"ok"},{status}], transcript}));
      if (failed) process.exitCode = 1;
    ' "$out/$name.show" "${@:6}"
    exit 0
  fi

  # Reuse the public synthetic responses for both the shell and viewer.
  case $name in
    band-scan-quectel|available-operators)
      if [[ $scenario == tty-slow* ]]; then sleep 2; fi
      sample=lte-scan-01
      if [[ $name == available-operators ]]; then
        sample=operator-scan-01
      elif [[ -f "$out/scanned" ]]; then
        sample=lte-scan-02
      fi
      if [[ $name == band-scan-quectel ]]; then touch "$out/scanned"; fi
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
                   (scenario === "after-empty" && process.argv[1].endsWith("-02.json")) ||
                   (scenario === "recover" && process.argv[1].endsWith("-01.json"))) {
          atctl.lines = ["AT+QOPS", "OK"];
        }
        if (scenario === "legacy") atctl.lines[2] = atctl.lines[2].replace(",-59,0", ",0");
        atctl.lines.splice(1, 0, "+QIURC: \"pdpdeact\",1");
        atctl.response = atctl.lines.join("\r\n") + "\r\n";
        if (scenario === "lines") atctl.lines.splice(2, 0, process.env.traffic);
        if (scenario === "response") atctl.response += process.env.traffic + "\r\n";
        if (scenario === "after-mixed" && process.argv[1].endsWith("-02.json"))
          atctl.response += "+QISEND: 19,19,0\r\n";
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
      if [[ $scenario == busy || ( $scenario == after-busy && -f $out/tcp-sends ) ]]; then
        body='+QENG: "servingcell","CONNECT","LTE"'
      fi ;;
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
      touch "$out/disconnect"; body=''
      if [[ $scenario == uncertain-extra ]]; then body='+UNEXPECTED: 1'; fi ;;
    *) fail "unexpected preset $name" ;;
  esac
  cmd=$(plutil -extract operation.command raw -o - "$out/$name.show")
  end=OK
  if [[ $name == restart-modem && ( $scenario == uncertain || $scenario == uncertain-usb ) ]]; then end=''; fi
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
# Keep the simulated USB locks separate from real collection, even when the
# fixture uses the same bus and address. Use the unmodified scripts and TOML.
TEST_DIR=${TEST_DIR:A}
scripts="$TEST_DIR/examples/${here:t}"
mkdir -p "$TEST_DIR/bin" "$scripts"
cp "$here"/{restart-modem,record-operator-list,record-lte-signals} "$scripts/"
ln -s "$here/lib" "$scripts/lib"
ln -s "$root/examples"/{presets,sequences} "$TEST_DIR/examples/"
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
  out=${reuse:-"$TEST_DIR/case $cases"}
  if [[ $scenario == output-file ]]; then : > "$out"; fi
  local -a args=("$scripts/$app" --output-dir "$out" --progress plain "$@")
  local rc=0
  if [[ $scenario == missing-atctl ]]; then
    # The scripts use /bin/zsh. Hide both the fake and any installed CLI.
    PATH="$TEST_DIR" "${args[@]}" </dev/null > "$TEST_DIR/console" 2>&1 || rc=$?
  elif [[ $scenario == tty-* ]]; then
    args=("$scripts/$app" --output-dir "$out" "$@")
    zpty progress 'export TERM=xterm-256color; stty cols 42; if [[ $scenario == tty-color* ]]; then unset NO_COLOR; fi; "${args[@]}" || rc=$?; print -r -- "$rc" > "$TEST_DIR/exit-$cases"'
    if [[ $app == restart-modem ]]; then
      zpty -wn progress $'y\n'
      if [[ $scenario == tty-color-usb ]]; then zpty -wn progress $'Y\n'; fi
    fi
    zpty -r progress > "$TEST_DIR/console"
    zpty -d progress
    rc=$(<"$TEST_DIR/exit-$cases")
  elif [[ $app == restart-modem && $scenario == (accept|cancel|uncertain*|retry-input|usb-*) ]]; then
    local answer=''
    [[ $scenario == cancel ]] || answer=yes
    if [[ $scenario == retry-input ]]; then answer=$'x\ny'; fi
    case $scenario in
      usb-decline) answer=$'yes\nno' ;;
      usb-empty) answer=$'yes\n' ;;
      usb-retry) answer=$'yes\nx\nYES' ;;
      usb-*|uncertain-usb) answer=$'yes\ny' ;;
    esac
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
  if (( expected == 0 )); then
    local task
    case $app in
      record-lte-signals)
        if [[ " $* " == *' --interval-seconds '* ]]; then task=定期測定; else task=単発測定; fi ;;
      record-operator-list) task=事業者一覧の取得 ;;
      restart-modem) task=モデムの再起動 ;;
    esac
    expect_order "[準備中] $task" '[確認済み] 対象機器' '[情報] 記録先' \
      '[実行中] モデム応答の確認' '[実行中] 機種の確認' '[確認済み] モデム' '[完了]'
    grep -Eq '^[0-9]{2}:[0-9]{2}:[0-9]{2}  (.*m)?\[準備中\]' "$TEST_DIR/console" ||
      fail "$scenario missing timestamp or preparation state"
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
  local file pattern='^(lte-scan|lte-gap|operator-scan)-[0-9]{8}-[0-9]{6}-[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}\.json$'
  for file in "${records[@]}"; do
    [[ ${file:t} =~ $pattern ]] || fail "$scenario unexpected name ${file:t}"
  done
  if (( $#records )); then
    if grep -Ei 'QPING|QNTP|QIDNSGIP|dnsgip|QIACT|dns/cache|QI(OPEN|SEND|RD|CLOSE)|SEND (OK|FAIL)|recv|closed|atctl_lte_seq|u001b|使用コマンド|測定準備|\[成功\]|\[実行中\]|\[待機中\]|\[完了\]|\[欠測\]' "${records[@]}"; then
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
# Compare text independently of terminal padding, color and line wrapping.
display_text() {
  /usr/bin/awk '{
    gsub(/\033\[[0-9;]*m/, "")
    gsub(/\r|　/, " ")
    gsub(/ +/, " ")
    print
  }' "$1"
}
expect_display() {
  local needle file content
  for file in "$TEST_DIR/console" "$out/collection-events.log"; do
    content=$(display_text "$file")
    for needle in "$@"; do
      [[ $content == *"$needle"* ]] || { cat "$file" >&2; fail "$scenario missing $needle in ${file:t}"; }
    done
  done
}
expect_order() {
  local needle file remainder
  for file in "$TEST_DIR/console" "$out/collection-events.log"; do
    remainder=$(display_text "$file")
    for needle in "$@"; do
      [[ $remainder == *"$needle"* ]] || { cat "$file" >&2; fail "$scenario missing or misordered $needle in ${file:t}"; }
      remainder=${remainder#*"$needle"}
    done
  done
}
# Ignore column padding, but check the full row and its order on both surfaces.
expect_row() {
  local file row=$1
  for file in "$TEST_DIR/console" "$out/collection-events.log"; do
    /usr/bin/awk -v row="$row" '{
      sub(/^[^ ]+  record-lte-signals  */, "")
      sub(/^ +/, "")
      gsub(/ +/, " ")
      if ($0 == row) found=1
    } END { exit !found }' "$file" ||
      { cat "$file" >&2; fail "$scenario missing row $row in ${file:t}"; }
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
    remainder=$(display_text "$file")
    for name in "${executed[@]}"; do
      command_text=$(plutil -extract operation.command raw -o - "$out/$name.show")
      [[ $remainder == *"$command_text"$'\n'* || $remainder == *"$command_text" ]] ||
        fail "$scenario missing $command_text in ${file:t}"
      remainder=${remainder#*"$command_text"}
    done
  done
}
scan=record-lte-signals
rss=band-scan-rssi-on-quectel
tcp=soracom-unified-endpoint-tcp-send-check
for app in "$scan" record-operator-list restart-modem; do
  help=$("$scripts/$app" --help)
  [[ $help == *'1台なら自動選択'*'restart-modem'*'--bus 番号 --address 番号'* ]] ||
    fail "$app --help USB selection"
  if [[ $app == restart-modem ]]; then
    [[ $help == *'USB切断、再検出'*'port-path'*'新しい番号を保存'* ]] || fail 'restart USB confirmation help'
  fi
  for word in '時刻  [状態]  操作  詳細' '[入力待ち]' '[待機中]' '[確認済み]' '[完了]' '[結果不明]' 'ATコマンド' 'collection-events.log' 'atctl/logs/' '--progress plain' 'NO_COLOR=1'; do
    [[ $help == *"$word"* ]] || fail "$app --help missing $word"
  done
  run_case 2 "$app" invalid --scan-after-send
  run_case 1 "$app" missing-atctl
  output=$(display_text "$TEST_DIR/console")
  [[ $output == *'[失敗] '*'atctl が見つかりません。'*'対処 '*'README-ja.md'*'「Macとモデムを準備する」'* &&
     $output != *HTML* && ! -e $out ]] || fail "$app missing CLI guidance or premature output"
  run_case 1 "$app" output-file
  output=$(display_text "$TEST_DIR/console")
  [[ $output == *"[失敗] 記録先の準備"*'対処 --output-dir '* ]] || fail "$app invalid recording directory"
  [[ -f $out && ! -s $out ]] || fail "$app modified an existing file"
done
run_case 2 "$scan" invalid --interval-seconds 10 --duration-seconds 30 --scan-after-send
run_case 2 "$scan" invalid --tcp-interval-seconds 10 --scan-after-send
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
expect_display '[確認済み] 走査範囲 LTE全バンドに設定済みです。変更はありません。' '[実行中] RSSI出力の設定 AT+QOPSCFG="displayrssi",1'
reject_display 'AT+QOPSCFG="scancontrol",2' '次の定期測定' '測定予定' '電波測定結果' '通信結果' '通信方式' '次のTCP'
run_case 1 "$scan" mismatch
(( ! $#executed )) || fail 'did not reject altered definition'
run_case 1 "$scan" rssi-error
expect_count band-scan-quectel 0
expect_display '[失敗] RSSI出力の設定 AT+QOPSCFG="displayrssi",1' 'RSSI出力を設定できません' '[未実行] 電波測定' 'マスク済みログ'
reject_display 'RSSI有効' 'PLMN'
run_case 1 "$scan" busy
expect_display '[失敗] 待受状態の確認 AT+QENG="servingcell"' '待受状態を確認できません' '登録が安定してから再開してください'
expect_count "$rss" 0
reject_display 'displayrssi' 'RSSI有効'
run_case 0 "$scan" configure
expect_count band-scan-lte-quectel 1
expect_count "$rss" 1
expect_count band-scan-quectel 1
expect_field 1 atctl.operation.command AT+QOPS
expect_preset_output
expect_display '[実行中] LTE全バンドの設定 AT+QOPSCFG="scancontrol",2' \
  '[実行中] 走査範囲の再確認' '[成功] 電波測定' 'LTEセル 4行' '[完了] 単発測定' '所要時間' '保存先'
reject_display '変更はありません' '使用コマンド'
grep -q 'RSSI 4/4' "$out/collection-events.log"
run_case 0 "$scan" legacy
grep -q 'RSSI 3/4' "$out/collection-events.log"
run_case 0 record-operator-list list
expect_preset_output
expect_display '[実行中] SIM準備状態の確認 AT+CPIN?' '[実行中] SIM識別情報の確認 AT+QCCID' \
  '[実行中] 事業者一覧の取得 AT+COPS=?' '[成功] 事業者一覧の取得' '[完了] 事業者一覧の取得' '所要時間' '保存先'
expect_count "$rss" 0
expect_count available-operators 1
expect_field 1 atctl.operation.command 'AT+COPS=?'
reject_display '電波測定結果' '通信結果' '次の定期測定'
grep -q '通信方式別 2行' "$out/collection-events.log"
run_case 1 record-operator-list locked
expect_display '[失敗] SIM準備状態の確認 AT+CPIN?' 'SIMの準備完了を確認できません' '[未実行] 事業者一覧の取得'
reject_display 'AT+QCCID' 'AT+COPS=?'
expect_count available-operators 0
print 'PASS arguments, USB selection, definition checks, LTE setup, RSSI and operator list'

run_case 1 restart-modem cancel
expect_count restart-modem 0
expect_display '[情報] 再起動要求 AT+CFUN=1,1' '[取消] 再起動手順' '再起動要求は未送信です'
reject_display '再起動の承認' '再起動要求の受付' '[完了]'
grep -Fq '[y/N]' "$TEST_DIR/console"
run_case 0 restart-modem accept
expect_count restart-modem 1
expect_count band-scan-quectel 0
expect_count "$rss" 0
expect_order '[情報] 再起動要求 AT+CFUN=1,1' '[注意] 再起動手順' '[入力待ち] 再起動しますか？ [y/N]' \
  '[確認済み] 再起動の承認' '[実行中] 再起動要求 AT+CFUN=1,1' '[確認済み] 再起動要求の受付' \
  '[待機中] USB切断' '[確認済み] USB切断' '[待機中] USB再検出' '[確認済み] USB再検出 Onyx候補' \
  '[完了] 再起動手順' '未確認 LTEの復帰' '記録先' '[情報] 次の操作' '同じ機器であることを確認し' \
  '単発で確認する場合' 'record-lte-signals --output-dir'
reject_display '再起動前と同じOnyx' '新しいUSB番号' '電波測定結果' '通信結果' '次の定期測定'
[[ $(<"$out/.onyx-target") == '8 7 2 0x84 0x03' ]] || fail 'target without a port path'
reuse="$out" run_case 0 record-operator-list legacy-target
reuse="$out" run_case 0 "$scan" normal
[[ $(<"$out/.onyx-target") == '8 7 2 0x84 0x03 2.11.3' ]] || fail 'existing five-field target'
reject_display '電波測定結果' '通信結果' '次の定期測定'
for scenario in uncertain uncertain-extra; do
  run_case 1 restart-modem "$scenario"
  expect_count restart-modem 1
  expect_order '[結果不明] 再起動要求' '[待機中] USB切断' '[確認済み] USB再検出' '[停止] 再起動手順' '未確認 LTEの復帰' '再送せず'
  reject_display '[完了]' '単発で確認する場合'
done
run_case 0 restart-modem retry-input
expect_order '[入力待ち]' '[注意] 確認入力' '[入力待ち]' '[確認済み] 再起動の承認'
reject_display '再起動前と同じOnyx' '新しいUSB番号'
expect_count restart-modem 1
run_case 1 restart-modem noninteractive
expect_count restart-modem 0
expect_display '[取消] 再起動手順' 'ターミナルから直接実行'
print 'PASS restart cancellation, unknown acceptance, confirmation and simulated USB disconnect/reconnect'

# Replay 1:4 -> 1:3. No AT traffic is permitted on the rediscovered device
# until the next explicitly invoked script.
old_target='1 4 2 0x84 0x03 2.11.3'
new_target='1 3 2 0x84 0x03 2.11.3'
prompt_text='再起動前と同じOnyxですか？ [y/N]'
expect_restart_only() {
  [[ "${(j: :)executed}" == 'modem-response model restart-modem' && $#records == 0 ]] ||
    fail "$scenario unexpected modem activity or saved scan"
}
run_case 0 restart-modem usb-change
expect_restart_only
expect_order '[確認済み] USB再検出 Onyx候補（bus=1 address=3）' 'USB番号 1:4 → 1:3' \
  'USB接続経路 2.11.3' "$prompt_text" '新しいUSB番号（1:3）を保存しました。' '[完了] 再起動手順' '未確認 LTEの復帰'
reject_display '--bus' 'AT+CGSN'
[[ $(<"$out/.onyx-target") == "$new_target" ]] || fail 'new address not saved'
reuse="$out" run_case 0 record-operator-list usb-change
expect_count available-operators 1
expect_field 1 context.address 3
expect_field 1 atctl.operation.command 'AT+COPS=?'
reuse="$out" run_case 0 "$scan" usb-change --interval-seconds 4 --duration-seconds 5
expect_count band-scan-quectel 2
expect_count restart-modem 1
expect_row '2 0 0 0 0'
[[ " $executed[*] " != *soracom-* && $#records == 3 ]] || fail 'unexpected traffic or recording count'
"$TEST_NODE" "$here/tests/check-viewer.mjs" "$out"/*/lte-scan-*.json "$out"/*/operator-scan-*.json
reuse="$out" run_case 0 "$scan" usb-change
expect_count band-scan-quectel 3
(( $#records == 4 )) || fail 'single scan after restart'
for i in {1..4}; do
  expect_field "$i" context.site_id "$(<"$out/.onyx-site")"
  expect_field "$i" context.bus 1
  expect_field "$i" context.address 3
  expect_field "$i" context.interface 2
  expect_field "$i" context.bulk_in 0x84
  expect_field "$i" context.bulk_out 0x03
done
if grep -q '2\.11\.3' "${records[@]}"; then fail 'USB port path in measurements'; fi
reuse="$out" run_case 1 "$scan" usb-moved
expect_count modem-response 4
expect_display '前回と同じUSB接続経路を確認できません。'
[[ $(<"$out/.onyx-target") == "$new_target" ]] || fail 'follow-up replaced saved path'
print 'PASS 1:4 -> 1:3, operator list, periodic and single scans, saved site and viewer'

for scenario in usb-decline usb-empty usb-moved usb-reused usb-lost usb-no-path usb-invalid usb-ambiguous \
                usb-endpoint usb-inspect usb-swapped uncertain-usb; do
  run_case 1 restart-modem "$scenario"
  expect_restart_only
  expected_target=$old_target
  if [[ $scenario == usb-no-path ]]; then expected_target='1 4 2 0x84 0x03'; fi
  [[ $(<"$out/.onyx-target") == "$expected_target" ]] || fail "$scenario changed saved target"
  reject_display '[完了]' '再起動要求は未送信です' '単発で確認する場合' 'を保存しました。'
  case $scenario in
    usb-decline|usb-empty|usb-swapped)
      expect_order "$prompt_text" '[停止] 再起動手順' '新しいUSB番号は保存していません。' ;;
    *) reject_display "$prompt_text" ;;
  esac
  case $scenario in
    usb-decline)
      reuse="$out" run_case 1 record-operator-list usb-change
      expect_restart_only
      expect_display '前回のUSB番号（1:4）と異なります。'
      reuse="$out" run_case 0 record-operator-list usb-change --bus 1 --address 3
      expect_count available-operators 1 ;;
    usb-moved|usb-reused|usb-lost|usb-no-path) expect_display '再起動前と同じUSB接続経路を確認できません。' ;;
    usb-invalid) expect_display 'USB接続経路を特定できません。' ;;
    usb-ambiguous) expect_display '複数の候補' ;;
    usb-inspect) expect_display 'USB接続経路が一覧と異なります。' ;;
    usb-endpoint) expect_display 'ATポートを1組に特定できません。' ;;
    usb-swapped) expect_display '選択したOnyxを確認できません。' ;;
    uncertain-usb) expect_display '再起動要求の受付結果は不明です。' ;;
  esac
done
zmodload zsh/system
zsystem flock -t 0 -f held_fd "$scripts/.locks/usb-1-3" || fail 'lock simulated new address'
run_case 1 restart-modem usb-locked
zsystem flock -u "$held_fd"
expect_restart_only
expect_display 'このOnyx（1:3）は別の処理で使用中です。'
reject_display "$prompt_text" '[完了]'
[[ $(<"$out/.onyx-target") == "$old_target" ]] || fail 'locked target replaced'
run_case 0 restart-modem usb-existing --bus 1 --address 4
expect_display '新しいUSB番号（1:3）を保存しました。' '--bus 1 --address 3'
run_case 0 restart-modem usb-other
expect_display '新しいUSB番号（1:3）を保存しました。' '--bus 1 --address 3'
run_case 0 restart-modem usb-retry
expect_order "$prompt_text" '[注意] 確認入力' "$prompt_text" '新しいUSB番号（1:3）を保存しました。'
expect_restart_only
run_case 0 restart-modem tty-color-usb
grep -Fq $'\033[33m[入力待ち]' "$TEST_DIR/console" || fail 'address prompt color'
grep -Fq "  $prompt_text" "$TEST_DIR/console" || fail 'narrow address prompt'
expect_restart_only
run_case 1 "$scan" path-recheck --interval-seconds 4 --duration-seconds 5
expect_count band-scan-quectel 1
expect_display '選択したOnyxを確認できません。'
print 'PASS refusal, USB mismatches, ambiguity, recheck, explicit selection and narrow terminal'

for traffic in '+QPING: 0,4,4,0,1,3,2' '+QNTP: 0,"2026/01/15,09:00:00+36"' '+QIURC: "dnsgip",0,2,120' \
    '+QIOPEN: 0,0' 'SEND OK' '+QISEND: 19,19,0' '+QIRD: 42' '+QIURC: "recv",0' 'AT+QICLOSE=0' '{"atctl_lte_seq":1}'; do
  export traffic
  for field in lines response; do
    run_case 1 "$scan" "$field"
    (( $#records == 1 )) || fail "unexpected files after mixed $field"
    expect_field 1 gap unverified
    expect_display '[結果不明] 電波測定 AT+QOPS' '通信の応答が混在'
    reject_display '[成功]' '[完了]'
  done
done
run_case 1 "$scan" empty --interval-seconds 10 --duration-seconds 12 --ping-interval-seconds 8
expect_count band-scan-quectel 1
expect_count restart-modem 0
expect_count soracom-ping-check 0
expect_field 1 result no_cells
expect_display '[欠測] 電波測定 AT+QOPS' '応答 OKのみ' '測定値 LTEセル 0行' '保存先' '自動再起動 実施なし' '停止条件の1回' '[停止] 定期測定' '残りの定期測定 停止時点で1回'
expect_display '通信間隔 8秒' 'restart-modem --output-dir' '--bus 8 --address 7'
expect_row '0 1 0 0 0'
expect_row 'PING 0 0 0 0'
reject_display 'PING通信の応答'
if grep -q '\[実行中\] PING通信' "$out/collection-events.log"; then fail 'PING after stop'; fi
print 'PASS response isolation and stop on empty scan'

run_case 1 "$scan" recover --interval-seconds 5 --duration-seconds 8 --stop-after-empty 2
expect_count band-scan-quectel 2
expect_field 1 result no_cells
expect_field 2 result ok
expect_display '[注意] 測定継続' '使用コマンド AT+QOPSCFG="scancontrol" AT+QCFG="nwscanmode" AT+QENG="servingcell"' '定期 2/2' '測定期間が終了しました。'
expect_row '成功 欠測 失敗 未実行 結果不明'
expect_row '1 1 0 0 0'
reject_display '通信結果' '通信方式' '通信後の測定' '通信成功ごと' '停止時点'
[[ " $executed[*] " != *soracom-* ]] || fail 'unexpected communication'
for method in ping ntp dns tcp; do
  seconds=8 name="soracom-$method-check" count=1
  if [[ $method == tcp ]]; then seconds=5 name=$tcp count=2; fi
  run_case 0 "$scan" "$method" --interval-seconds 10 --duration-seconds 14 --$method-interval-seconds "$seconds"
  expect_count band-scan-quectel 2
  expect_count "$rss" 1
  expect_count "$name" "$count"
  reject_display '通信後（' '通信後の測定'
  expect_field 1 result ok
  expect_field 2 result ok
  expect_display '[完了] 定期測定' '定期測定予定 2回' '測定条件' '測定開始' '測定終了' '電波測定結果（回）' '通信結果（回）' "次の${(U)method}通信"
  expect_row '2 0 0 0 0'
  expect_row '通信方式 実行 成功 失敗 結果不明'
  expect_row "${(U)method} $count $count 0 0"
  reject_display '通信成功ごと' '測定のタイミング' '停止時点'
  reject_display 'AT+QIACT=1' 'AT+QIACT=9'
  case $method in
    ping) expect_display '[実行中] PING通信 pong.soracom.io' '使用コマンド AT+QIACT? AT+QPING' '[成功] PING通信 送信 4・受信 4・損失 0' ;;
    ntp)  expect_display '[実行中] NTP通信 100.127.0.123' '使用コマンド AT+QIACT? AT+QNTP' '[成功] NTP通信 2026/01/15,09:00:00+36' '時計変更 なし' ;;
    dns)  expect_display '[実行中] DNSキャッシュ設定の確認 AT+QICFG="dns/cache"' '使用コマンド AT+QIACT? AT+QIDNSGIP' '[成功] DNS通信 アドレス 2件・TTL 120秒' ;;
    tcp)  expect_display '[実行中] TCP通信 unified.soracom.io:23080' '使用コマンド AT+QIACT? AT+QIOPEN AT+QISEND AT+QIRD AT+QICLOSE' ;;
  esac
  if [[ $method != tcp ]]; then reject_display 'AT+QICLOSE'; fi
  if [[ $method == dns ]]; then
    expect_count dns-cache-quectel 1
    grep -q 'アドレス 2件' "$out/collection-events.log"
  elif [[ $method == tcp ]]; then
    [[ $(<"$out/tcp-sends") == $'{"atctl_lte_seq":1}\n{"atctl_lte_seq":2}' ]] || fail 'TCP sequence numbers'
    [[ "${(j: :)executed}" == *"band-scan-quectel $tcp "*"band-scan-quectel $tcp" ]] || fail 'scan must win the TCP tie'
    grep -q '確認応答受信・送信番号2・19バイト・切断済み' "$out/collection-events.log"
    grep -q '次のTCP' "$out/collection-events.log"
  else
    [[ ! -e $out/tcp-sends ]] || fail 'unexpected TCP send'
  fi
  print -r -- "PASS two scans with $method between them"
  # Read this site's list after measurement, just as in the user guide.
  "$scripts/record-operator-list" --output-dir "$out" --progress plain </dev/null > "$TEST_DIR/console" 2>&1 ||
    { cat "$TEST_DIR/console" >&2; fail "operator list after $method"; }
  "$TEST_NODE" "$here/tests/check-viewer.mjs" "${records[@]}" "$out"/*/operator-scan-*.json
done
run_case 0 "$scan" tcp-end --interval-seconds 10 --duration-seconds 5 --tcp-interval-seconds 5 --scan-after-send
expect_count band-scan-quectel 1
expect_count "$tcp" 0
grep -q '期間内に送信予定はありません' "$out/collection-events.log"
for scenario in tcp-unacked tcp-close tcp-misplaced; do
  run_case 1 "$scan" "$scenario" --interval-seconds 10 --duration-seconds 14 --tcp-interval-seconds 5 --scan-after-send
  expect_count band-scan-quectel 1
  expect_count "$tcp" 1
  [[ $(<"$out/tcp-sends") == '{"atctl_lte_seq":1}' ]] || fail 'TCP counter did not restart at 1'
  expect_row 'TCP 1 0 0 1'
  expect_row '通信成功ごと 0 0 0 0 0'
  expect_row '合計 1 0 0 0 0'
  grep -q '後続の走査・通信を停止' "$out/collection-events.log"
  expect_display '記録上のコマンド（完了未確認）' 'AT+QISEND'
  reject_display '確認応答受信' '使用コマンド'
done
print 'PASS TCP numbering, end time, incomplete ACK, misplaced SEND OK and failed close'
run_case 1 "$scan" incomplete --interval-seconds 10 --duration-seconds 14 --dns-interval-seconds 8 --scan-after-send
expect_count band-scan-quectel 1
grep -q '後続の走査・通信を停止' "$out/collection-events.log"
expect_display '記録上のコマンド（完了未確認）' 'AT+QIDNSGIP'
run_case 0 "$scan" activate --interval-seconds 10 --duration-seconds 6 --ntp-interval-seconds 4
expect_display '使用コマンド AT+QIACT? AT+QIACT=1 AT+QNTP'
reject_display 'AT+QIACT=9' 'AT+QICLOSE'
run_case 1 "$scan" recheck --interval-seconds 4 --duration-seconds 5
expect_count serving-cell-quectel 1
expect_count band-scan-quectel 1
gaps=("$out"/*/lte-gap-*.json(N))
scans=("$out"/*/lte-scan-*.json(N))
(( $#gaps == 1 && $#scans == 1 )) || fail 'expected one scan and one skipped slot'
[[ $(plutil -extract gap raw -o - "$gaps[1]") == conditions ]] || fail 'wrong skipped slot'
[[ $(plutil -extract result raw -o - "$scans[1]") == ok ]] || fail 'first scan failed'
expect_display '使用コマンド AT+QOPSCFG="scancontrol" AT+QCFG="nwscanmode"' 'LTEセルの走査は実行していません'
expect_row '1 0 0 1 0'
reject_display '使用コマンド　AT+QOPSCFG="scancontrol"　AT+QCFG="nwscanmode"　AT+QENG' '定期 2/2　AT+QOPS'
run_case 1 "$scan" scan-error --interval-seconds 60 --duration-seconds 120
expect_field 1 result error
expect_display '測定間隔 1分' '[失敗] 電波測定 AT+QOPS' '測定に失敗しました' '残りの定期測定 停止時点で2回'
expect_row '0 0 1 0 0'
run_case 1 "$scan" scan-timeout
expect_field 1 result timeout
expect_display '[失敗] 電波測定 AT+QOPS' '測定がタイムアウトしました'
export traffic='SEND OK'
run_case 1 "$scan" response --interval-seconds 30 --duration-seconds 60
expect_row '0 0 0 0 1'
expect_display '残りの定期測定 停止時点で2回'
run_case 1 "$scan" unmasked --interval-seconds 10 --duration-seconds 6 --ntp-interval-seconds 4 --scan-after-send
expect_count band-scan-quectel 1
expect_display '[結果不明] NTP通信' '通信の成否を確認できません'
reject_display 'AT+QIACT' 'AT+QNTP' '時計変更'
expect_row 'NTP 1 0 0 1'
run_case 1 "$scan" ntp-error --interval-seconds 8 --duration-seconds 6 --ntp-interval-seconds 4 --scan-after-send
expect_count band-scan-quectel 1
expect_order '[失敗] NTP通信' '[停止] 定期測定'
expect_row 'NTP 1 0 1 0'
for app in record-operator-list restart-modem; do
  run_case 0 "$app" tty-color
  grep -Fq $'\033[32m[完了]' "$TEST_DIR/console" || fail "TTY color $app"
  if [[ $app == restart-modem ]]; then
    grep -Fq $'\033[33m[入力待ち]' "$TEST_DIR/console" || fail 'prompt color'
    grep -Eq '^  再起動しますか？ \[y/N\]' "$TEST_DIR/console" || fail 'narrow prompt wraps mid-question'
  fi
  run_case 0 "$app" tty-plain --progress plain
  reject_display $'\033' '経過 '
done
for app in "$scan" record-operator-list; do
  run_case 0 "$app" tty-slow
  expect_order '[待機中]' '[成功]' '[完了]' '所要時間' '保存先'
  grep -Fq '経過 ' "$TEST_DIR/console" || fail "missing elapsed clock $app"
  reject_display $'\033'
done
run_case 0 "$scan" tty-color
grep -Fq $'\033[32m[成功]' "$TEST_DIR/console" || fail 'TTY color'
run_case 1 "$scan" tty-color-empty
grep -Fq $'\033[33m[欠測]' "$TEST_DIR/console" || fail 'TTY missing data'
run_case 1 "$scan" tty-color-timeout
grep -Fq $'\033[31m[失敗]' "$TEST_DIR/console" || fail 'TTY error'
run_case 0 "$scan" tty-plain --progress plain --interval-seconds 4 --duration-seconds 5
expect_display '[成功] 電波測定' '次の定期測定' '終了予定' '成功 2回' '結果不明 0回'
reject_display 'あと ' '経過 ' $'\033'
run_case 0 "$scan" tty-no-color --interval-seconds 4 --duration-seconds 5
expect_display '[成功] 電波測定' '次の定期測定' 'AT+QENG="servingcell"' '成功 2回' '結果不明 0回'
reject_display $'\033'
grep -Fq 'あと ' "$TEST_DIR/console" || fail 'TTY countdown'
grep -Fq '使用コマンド　AT+QOPSCFG="scancontrol"　AT+QCFG="nwscanmode"　AT+QENG="servingcell"' \
  "$out/collection-events.log" || fail 'narrow TTY wrapped the log'
run_case 0 "$scan" tty-after --progress plain --interval-seconds 8 --duration-seconds 9 --ntp-interval-seconds 5 --scan-after-send
expect_display '予定時刻ごと' '通信成功ごと' '合計' '成功 3回' '次のNTP通信' '（定期1回・追加1回）' '通信結果（回）'
reject_display 'あと ' '経過 ' $'\033'
grep -Fq '2回（定期1回・追加1回）' "$TEST_DIR/console" || fail 'narrow measurement breakdown'
print 'PASS command display, branches, incomplete checks, failures and narrow TTY with and without color'

# Each verified exchange must be followed by exactly one set of checks and
# one scan. The regular scan after it must keep its original deadline.
recheck='band-scan-config-quectel network-scan-mode-quectel serving-cell-quectel'
for method in ping ntp dns tcp; do
  name="soracom-$method-check"
  if [[ $method == tcp ]]; then name=$tcp; fi
  run_case 0 "$scan" "after-$method" --scan-after-send --interval-seconds 8 --duration-seconds 9 --$method-interval-seconds 5
  expect_count "$name" 1
  expect_count band-scan-quectel 3
  expect_count "$rss" 1
  [[ "${(j: :)executed}" == *"$name $recheck band-scan-quectel $recheck band-scan-quectel" ]] ||
    fail "$method missing post-send scan or next regular scan"
  expect_display "${(U)method}通信後（1回目） AT+QOPS" '定期 2/2 AT+QOPS' '測定成功 2回（定期1回・追加1回）' '（2/2）' '通信後の測定 有効'
  expect_row '測定のタイミング 成功 欠測 失敗 未実行 結果不明'
  expect_row '予定時刻ごと 2 0 0 0 0'
  expect_row '通信成功ごと 1 0 0 0 0'
  expect_row '合計 3 0 0 0 0'
  expect_row "${(U)method} 1 1 0 0"
  (( $#records == 3 )) || fail "$method scan count"
  "$TEST_NODE" -e '
    const assert = require("node:assert/strict");
    const [first, extra, next] = process.argv.slice(2).map(file => require(file))
      .sort((a, b) => Date.parse(a.started_at) - Date.parse(b.started_at));
    const log = require("node:fs").readFileSync(process.argv[1], "utf8");
    for (const [label, instant] of [["測定開始", first.started_at], ["測定終了", next.finished_at]]) {
      assert.ok(log.includes(label + "  " + instant.slice(0, 19).replace("T", " ")));
    }
    for (const scan of [first, extra, next]) {
      assert.equal(scan.result, "ok");
      assert.equal(scan.serving_state, "NOCONN");
      assert.equal(scan.atctl.operation.command, "AT+QOPS");
      assert.equal(scan.context.run_id, first.context.run_id);
    }
    assert.equal(Date.parse(next.scheduled_at) - Date.parse(first.scheduled_at), 8000);
    assert(Date.parse(first.finished_at) < Date.parse(extra.scheduled_at));
    assert(Date.parse(extra.scheduled_at) <= Date.parse(extra.started_at));
    assert(Date.parse(extra.started_at) < Date.parse(next.scheduled_at));
  ' "$out/collection-events.log" "${records[@]}"
  "$scripts/record-operator-list" --output-dir "$out" --progress plain </dev/null > "$TEST_DIR/console" 2>&1 ||
    fail "operator list after $method"
  "$TEST_NODE" "$here/tests/check-viewer.mjs" "${records[@]}" "$out"/*/operator-scan-*.json
  print -r -- "PASS $method immediate scan and unchanged regular schedule"
done

run_case 0 "$scan" ping-lost --interval-seconds 6 --duration-seconds 8 --ping-interval-seconds 4 --scan-after-send
expect_count soracom-ping-check 1
expect_count band-scan-quectel 2
expect_display '[失敗] PING通信 応答なし'
expect_row '通信成功ごと 0 0 0 0 0'
expect_row '合計 2 0 0 0 0'
expect_row 'PING 1 0 1 0'

for scenario in after-busy after-empty after-mixed; do
  run_case 1 "$scan" "$scenario" --interval-seconds 8 --duration-seconds 10 --tcp-interval-seconds 4 --scan-after-send
  expect_count "$tcp" 1
  expect_count serving-cell-quectel 2
  expect_count restart-modem 0
  expect_display '[停止] 定期測定' '残りの定期測定 停止時点で1回'
  expect_row '予定時刻ごと 1 0 0 0 0'
  expect_row 'TCP 1 1 0 0'
  extra=("$out"/*/lte-gap-*.json(N))
  if [[ $scenario == after-empty ]]; then extra=("$records[2]"); fi
  (( $#extra == 1 && $#records == 2 )) || fail "$scenario expected one regular and one extra record"
  case $scenario in
    after-busy)
      expect_count band-scan-quectel 1
      [[ $(plutil -extract gap raw -o - "$extra[1]") == conditions ]] || fail 'idle check gap'
      expect_display '待受状態を確認できません'
      expect_row '通信成功ごと 0 0 0 1 0'
      expect_row '合計 1 0 0 1 0' ;;
    after-empty)
      expect_count band-scan-quectel 2
      [[ $(plutil -extract result raw -o - "$extra[1]") == no_cells ]] || fail 'missing cells'
      expect_display '停止条件の1回'
      expect_row '通信成功ごと 0 1 0 0 0'
      expect_row '合計 1 1 0 0 0' ;;
    after-mixed)
      expect_count band-scan-quectel 2
      [[ $(plutil -extract gap raw -o - "$extra[1]") == unverified ]] || fail 'mixed response gap'
      expect_display '通信の応答が混在'
      expect_row '通信成功ごと 0 0 0 0 1'
      expect_row '合計 1 0 0 0 1' ;;
  esac
done
print 'PASS no extra scan after total PING loss, stop on busy, empty and mixed post-send responses'

# Both schedules coincide at 10 s. The second extra scan follows the last
# scheduled measurement and must not move the end of the series.
run_case 0 "$scan" after-tie --interval-seconds 10 --duration-seconds 14 --tcp-interval-seconds 5 --scan-after-send
expect_count band-scan-quectel 4
expect_count "$tcp" 2
[[ "${(j: :)executed}" == *"$tcp $recheck band-scan-quectel $recheck band-scan-quectel $tcp $recheck band-scan-quectel" ]] ||
  fail 'wrong order on coincident deadlines'
(( $#records == 4 )) || fail 'missing scans on coincident deadlines'
expect_display '測定とTCPが同時刻' 'TCP通信後（1回目）' 'TCP通信後（2回目）'
expect_row '予定時刻ごと 2 0 0 0 0'
expect_row '通信成功ごと 2 0 0 0 0'
expect_row '合計 4 0 0 0 0'
expect_row 'TCP 2 2 0 0'
print 'PASS TCP tie, numbering, separate counts and extra scan after the last regular slot'
print -r -- "PASS $cases offline collection cases"
