# Compare LTE signals by carrier using SORACOM Onyx

[日本語](README-ja.md) · [Back to atctl](../../README.md)

Compare the strength and consistency of LTE signals at a planned installation
site during the hours that matter to you. Record scans from an Onyx modem on a
Mac, then open the JSON files in a browser. Scanning does not switch or lock
the modem to a carrier.

## Try it without a modem

1. Get the [atctl source tree](https://github.com/uchimanajet7/atctl).
   If you downloaded it from GitHub's **Code** menu, extract it first.
2. In Finder, go to `examples/compare-lte-signals-by-carrier/` and open
   [compare-lte-signals.html](compare-lte-signals.html) in a browser with
   JavaScript enabled.
3. Drop the adjacent [sample-data](sample-data/) folder into the outlined area.
   You can also click **記録を開く** (Open records) to select the folder or all
   three JSON files. If prompted, check the folder name before continuing.

The viewer is in Japanese and processes the files locally. You can use it
without a server, atctl, Node.js or a SIM. All sample data is fictional.

**Only Alpha appears initially.** With a single operator list, the viewer
selects networks marked available or current at the time of that query.
Change **比較するネットワーク** (Networks to compare) to see how the comparison changes.

| Filter | Comparison rows | Chart points | Source rows |
|---|---:|---:|---:|
| Available or current at query time | 1 | 2 | 4 |
| All LTE networks on the selected list, including forbidden and unknown | 2 | 4 | 6 |
| All networks seen in scans | 3 | 6 | 8 |

Alpha has a median signal strength of −86 dBm. Beta has a stronger median
of −75 dBm but is marked forbidden. Gamma appears in the scans only. Check
**事業者一覧の照会結果** (Operator query results) to see the list behind the filter.

## Measure at your site

### Prepare the Mac and modem

- Use an Apple Silicon Mac with macOS 12 or later, zsh in Terminal, a SORACOM
  Onyx (Quectel EG25-G) and a SIM configured for LTE registration.
- Keep the repository layout intact in a writable location. The scripts load
  the [Quectel presets](../presets/quectel.toml) directly and use the
  [SORACOM Sequences](../sequences/soracom.toml) for optional traffic.
- Read the definitions and [authorization rules](../../docs/SAFETY.md#direct-send-policy)
  first. The scripts check the operations and pass `--yes --allow-unknown`
  for some scan and setup commands. You will not receive a separate atctl
  prompt for each operation. Restarting the modem requires confirmation.

In Terminal, type `cd ` with a trailing space, drag the repository root
(the folder containing `Cargo.toml` and `examples`) from Finder and press
Return. If you need atctl, follow the [installation guide](../../docs/INSTALL.md).
For Homebrew, run the following command.

```zsh
brew install uchimanajet7/atctl/atctl
```

Optional traffic requires an atctl build that can receive complete replies
across multiple reads. If the installed release lacks that support, set up
the [build tools](../../docs/DEVELOPMENT.md#required-tools-and-libraries)
and use the CLI from this checkout in the same terminal.

```zsh
cargo build --locked && export PATH="$PWD/target/debug:$PATH"
command -v atctl
```

Insert the SIM and connect the Onyx. If macOS requests USB access, check the
device name. Close other apps using the modem and wait for LTE idle mode.

```zsh
atctl --version
atctl devices
```

The scripts select a single Quectel `EG25-G` automatically. If several match
or USB numbers change, identify the device and append `--bus NUMBER --address NUMBER`
to each script invocation using the numbers shown by `atctl devices`.
See [USB troubleshooting](../../docs/TROUBLESHOOTING.md#usb-modem-is-not-visible-in-the-usb-tree)
if you cannot find the modem.

### Take one measurement

Start in the repository root. This example creates `measurements/site-a` next
to the repository. Use a separate folder per site. Its name becomes the site
label, so avoid personal names and addresses.

```zsh
records="$PWD/../measurements/site-a"
cd examples/compare-lte-signals-by-carrier
./record-lte-signals --output-dir "$records"
```

The script checks the modem response, model, automatic network mode
(`nwscanmode=0`) and idle state (`NOCONN`). It selects all LTE bands for
scanning if needed and enables RSSI output once at startup. These settings
are left in place when the script exits. See
[scan settings and RSSI](../../docs/PRESETS.md#include-rssi-in-quectel-lte-scans).

When the script reports the saved file and cell count, open your recording
folder in the viewer. If the samples are still open, expand
**読み込んだ記録を確認・解除** (Review loaded records) and click **すべて外す**
(Remove all) first. A single scan shows a point per network. Reopen the
folder after collecting more records.

### Record a series

In the same terminal, choose an interval and duration in seconds. The example
below schedules seven scans five minutes apart, including the start and end
of a 30-minute period. Press Control+C to stop early.

```zsh
./record-lte-signals --output-dir "$records" \
  --interval-seconds 300 --duration-seconds 1800
```

The terminal shows the next scan time and planned end time. The final reply
may arrive after the end time. All three scripts use `caffeinate -di` while
running to prevent display sleep and idle system sleep. Keep the lid open on
a MacBook.

### Filter by the SIM's operator list

After scanning, query the list using the same output folder. Repeat this
step after changing SIMs.

```zsh
./record-operator-list --output-dir "$records"
```

Open the list together with the scans. If there are several lists, select
the query you want to use. The list only filters the view. Opening scans
alone lets you compare all observed networks.

## Read the terminal output

All three scripts show the local time, the action in Japanese and the reviewed
AT command in parentheses. The script handles the commands. You do not need
to type them. Check the result following the action. An excerpt from a
single scan looks like this.

```text
11:59:29  走査範囲を4G全バンドに設定します（AT+QOPSCFG="scancontrol",2）。
11:59:29  走査範囲を再確認します（AT+QOPSCFG="scancontrol"）。
11:59:29  無線方式を再確認します（AT+QCFG="nwscanmode"）。
11:59:29  待受状態を再確認します（AT+QENG="servingcell"）。
11:59:29  4GセルのRSSI出力を有効にします（AT+QOPSCFG="displayrssi",1）。
11:59:29  測定準備完了　4G全バンド・RSSI出力設定済み・待受中
11:59:30  4Gセルを走査します（AT+QOPS）。
11:59:58  電波測定成功　PLMN 10 件　4Gセル 38 行　RSSI 38/38 行　走査から保存まで 28 秒
```

When all LTE bands are already selected, **変更はありません** means the
script skipped the band setting. The RSSI count shows the rows with RSSI
over all LTE rows. Starting with scan 2, each scan in a series shows its
number and groups the commands used to recheck conditions.

| Action | AT commands | What to check |
|---|---|---|
| Check the device | `AT`, `AT+CGMM` | Response and model |
| Check scan conditions | `AT+QOPSCFG="scancontrol"`, `AT+QCFG="nwscanmode"`, `AT+QENG="servingcell"` | Bands, automatic mode and idle state |
| Set LTE bands | `AT+QOPSCFG="scancontrol",2` | Applied only when needed, then read back |
| Request RSSI | `AT+QOPSCFG="displayrssi",1` | Once at startup |
| Scan | `AT+QOPS` | Network, cell and RSSI counts |
| Check the SIM | `AT+CPIN?`, `AT+QCCID` | Readiness and ID response. The number stays hidden |
| List operators | `AT+COPS=?` | Rows by network technology and saved path |
| Restart | `AT+CFUN=1,1` | Confirmation, acceptance, USB disconnect and rediscovery. Check LTE readiness separately |

Use `--help` for usage and output guidance, `--progress plain` to stop
per-second updates and `NO_COLOR=1` to turn off colors. Text results remain
available in both modes.

## Read and export the results

1. Choose a site and **期間・時間帯** (Date and time range). Compare successful
   scans with the number of times each network appeared.
2. For each network code (PLMN) and scan, the viewer uses the strongest RSRP
   among cells that are not barred (CBA=0). Compare medians, the weakest
   observations and RSRQ. Tied cells contribute their median RSRQ. The source
   table also shows RSSI when available.
3. Use **同じ測定で2つのネットワークを比べる** to compare two networks in the
   same scans. Check **周波数帯別の比較** for results by band. Select a point
   on the chart to inspect the corresponding cell records.
4. Save the carrier comparison, band comparison, operator list or source data
   as CSV, TSV or JSON from the corresponding table.

Radio measurements alone cannot establish whether a network will accept the
SIM or what throughput it will deliver. Dated folders contain `lte-scan-*.json`,
`operator-scan-*.json` and `lte-gap-*.json` for skipped or unverified scans.
`collection-events.log` records progress. The `atctl/` folder contains masked
history and logs. Review site labels, cell IDs and file paths before sharing.

## Optional traffic during a series

By default, the script schedules no traffic. For a series, you may add one
of the following options. Traffic uses the Onyx SIM and can incur charges.
The Sequence activates PDP context 1 if needed.

| Option | Action |
|---|---|
| `--ping-interval-seconds` | Send four requests to `pong.soracom.io` per run |
| `--ntp-interval-seconds` | Read the time from `100.127.0.123` without setting the modem clock |
| `--dns-interval-seconds` | Check the DNS cache setting and resolve `ntp.soracom.io` |
| `--tcp-interval-seconds` | Send a numbered JSON message to [SORACOM Unified Endpoint](https://users.soracom.io/ja-jp/docs/unified-endpoint/entry-points/) at `unified.soracom.io:23080` |

This example schedules one NTP query 18 minutes after the start.

```zsh
./record-lte-signals --output-dir "$records" \
  --interval-seconds 300 --duration-seconds 1800 --ntp-interval-seconds 1080
```

To send TCP traffic at minutes 12 and 24 of a 30-minute series, run this
example on its own. Check the SIM group's [forwarding settings](https://users.soracom.io/ja-jp/docs/unified-endpoint/feature/)
first. Enabled services may receive the messages.

```zsh
./record-lte-signals --output-dir "$records" \
  --interval-seconds 300 --duration-seconds 1800 --tcp-interval-seconds 720
```

The script passes `{"atctl_lte_seq":1}` and then `{"atctl_lte_seq":2}` to
[`soracom-unified-endpoint-tcp-send-check`](../sequences/soracom.toml).
The UTF-8 payload contains only the send number, with no trailing newline,
measurements or SIM identifiers. Each run starts at 1 and increments once
per TCP send attempt. Scans and acknowledgement checks do not increment it.
The terminal and `collection-events.log` show the send number and TCP
acknowledgement. The script requires the Sequence to finish successfully,
including the acknowledgement and socket close. This confirms TCP delivery
to the peer. Check the destination service separately for processing.

Each request shows the method and destination first. After execution,
**使用コマンド** lists command names from the masked transcript in first-use
order. Repeated queries appear once. The payload stays hidden. Each Sequence
checks `AT+QIACT?` and only lists `AT+QIACT=1` if it activated the context.

| Method | Main AT commands | Result |
|---|---|---|
| PING | `AT+QPING` | Sent, received and lost counts |
| NTP | `AT+QNTP` | Time returned, with no modem clock change |
| DNS | `AT+QICFG="dns/cache"`, `AT+QIDNSGIP` | Cache setting before lookup, address count and TTL |
| TCP | `AT+QIOPEN`, `AT+QISEND`, `AT+QIRD`, `AT+QICLOSE` | Send number, acknowledgement and bytes |

For example, a TCP acknowledgement looks like this.

```text
12:30:08  TCP確認応答を受信しました　送信番号 1　19 バイト
12:30:08  使用コマンド　AT+QIACT?　AT+QIOPEN　AT+QISEND　AT+QIRD　AT+QICLOSE
```

**完了未確認** means that a command in the transcript does not establish delivery.
The first request is due after the specified interval. Scans take priority
when both are due. No new request starts at or after the end time. DNS can
return a cached result. Without other traffic, a gap at least as long as
the [idle timeout](https://support.soracom.io/hc/en-us/articles/58765553358489-Will-My-IoT-SIM-Session-Timeout-After-a-Certain-Amount-of-Time)
may allow the connection to expire before the next request. Check the log
for traffic results. If a scan includes a traffic reply, the script marks
the scan as unverified and stops.

## If a scan returns no measurements

For example, a failed idle check identifies the command and tells you to
end other traffic and wait for stable registration. The scan did not run.

```text
12:35:00  待受状態を確認できません（AT+QENG="servingcell"）。通信を終了し、登録が安定してから再開してください。　マスク済みログ /path/to/records/atctl/logs
```

| Display | Meaning |
|---|---|
| 欠測 | The response contained no LTE cell measurements. The viewer shows セル応答なし |
| 失敗 or タイムアウト | The scan failed or timed out. The viewer counts エラー and タイムアウト separately |
| 未実行 | Timing or a pre-scan condition prevented the scan |
| 結果不明 | The response could not be matched to the scan, including mixed traffic replies |

The viewer treats an `AT+QOPS` reply containing only `OK` as a missing
measurement and excludes it from signal statistics. By default, the series
stops after one such reply and keeps the records collected so far. Check
`collection-events.log` and `atctl/logs/` for the idle state, settings and
errors. The script never restarts the modem automatically.

To restart manually, stop recording first. A restart interrupts connectivity.

```zsh
./restart-modem --output-dir "$records"
```

Check the target. At `[y/N]` enter `y` or `yes` to restart once. Press Return
or enter `n` to cancel. After USB rediscovery, wait for LTE idle mode and
try a single scan.

## Other options

| Setting | Purpose |
|---|---|
| `--stop-after-empty COUNT` | Stop a series after this many consecutive `OK`-only replies. Defaults to 1 |
| `--progress plain` | Turn off per-second progress updates in all three scripts. Defaults to `auto` |
| `NO_COLOR=1` | Prefix a command with this variable to disable terminal colors |
| `--interface NUMBER --bulk-in 0xNN --bulk-out 0xNN` | Override USB interface 2 and its detected endpoints. Supply all three together |
| `--help` | Print usage for the selected script |

Use positive integer seconds and counts. Specify `--interval-seconds` and
`--duration-seconds` together.

## References

- [Quectel AT Commands Manual, sections 6.14–6.15 on scan settings and results](https://forums.quectel.com/uploads/short-url/w8Y0o7voqL5apyCaZtpszM0up1D.pdf#page=98)
- [3GPP TS 36.214 on physical layer measurements](https://www.etsi.org/deliver/etsi_ts/136200_136299/136214/15.05.00_60/ts_136214v150500p.pdf#page=11)
- [3GPP TS 36.101 on bands and channel numbers](https://www.etsi.org/deliver/etsi_ts/136100_136199/136101/18.09.00_60/ts_136101v180900p.pdf#page=194)
- [SORACOM endpoints](https://users.soracom.io/ja-jp/docs/air/endpoints/) · [Operator selection](https://docs.soracom.io/en/developers/at-commands#operator-selection)
