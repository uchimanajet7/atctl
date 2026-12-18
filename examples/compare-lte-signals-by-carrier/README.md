# Compare 4G (LTE) signals by carrier using SORACOM Onyx

[日本語](README-ja.md) · [Back to atctl](../../README.md)

Compare the strength and consistency of LTE signals at a planned installation
site during the hours that matter to you. Record scans from an Onyx modem on a
Mac, then open the JSON files in a browser. Scanning does not switch or lock
the modem to a carrier.

Get the [atctl source tree](https://github.com/uchimanajet7/atctl) for the
samples and recording scripts. If you downloaded it from GitHub's **Code**
menu, extract it first. To start with an Onyx, go to
[Measure at your site](#measure-at-your-site).

If you have recordings, drop the files or folder into the
[viewer](compare-lte-signals.html). Scans alone are enough. Include the
SIM operator list to narrow the comparison to carriers that were available
or registered at the time of the query.

If you have no recordings, see **測定記録がない場合** below the drop area.
**モデムなしで試す** explains how to open the sample. Under **自分で測定する**,
**Onyxで測定する手順** opens the [Japanese guide](README-ja.md) in a new tab.
This section disappears when records load and returns when you remove the last one.

## Try it without a modem

1. In Finder, go to `examples/compare-lte-signals-by-carrier/` and open
   [compare-lte-signals.html](compare-lte-signals.html) in a browser with
   JavaScript enabled.
2. Drag the adjacent [sample-data](sample-data/) folder anywhere on the page.
   The entire window becomes the drop target during a file drag.
   Alternatively, use **フォルダーを選択…** (Select folder) to open the same
   folder or **ファイルを選択…** (Select files) to open all six JSON files
   together (five scans and one operator list).
   If prompted, check the folder name before continuing.

The HTML file alone can compare saved records. To display the icon in the
browser tab and page heading, keep [favicon.svg](favicon.svg) next to the HTML file.
The viewer is in Japanese and processes the files locally without a server,
atctl, Node.js or a SIM.
All sample data is fictional.

**Only Alpha appears initially.** With a single operator list, the viewer
selects networks marked available or current at the time of that query.
To compare all three fictional carriers, choose **測定で見つかったすべて**
(All networks seen in scans) under **比較条件** (Comparison filters) →
**比較対象** (Networks to compare).

Under **電波の推移** (Signal trends), the three lines share one chart.
Select **経過時間** (Elapsed time) and choose **scan 3 at 10 minutes**.
Alpha (−78 dBm) is stronger than Gamma (−86 dBm) and Beta (−96 dBm).
Choose **次の測定** (Next scan) to see Beta regain the lead at 15 minutes.

With **scan 4 at 15 minutes** still selected, switch to **品質（RSRQ、dB）**
(Signal quality). Alpha and Beta both measured −13 dB, so their points
overlap. A note below the chart identifies the tie, and the table shows
both readings. Choose **個別に表示** (Individual charts) to see all three
networks separately on the same scale.

| Filter | Comparison rows | Observations per network | Source rows |
|---|---:|---:|---:|
| Available or current at query time | 1 | 5 of 5 | 10 |
| All LTE networks on the selected list, including forbidden and unknown | 2 | 5 of 5 | 15 |
| All networks seen in scans | 3 | 5 of 5 | 20 |

Alpha has a median signal strength of −86 dBm. Beta has a stronger median
of −75 dBm but is marked forbidden. Gamma appears in the scans only. Check
**一覧を確認** (View list) to see the list behind the filter. Use
**比較条件に戻る** to return to the filters.

## Measure at your site

### 1. Prepare the Mac and modem

- Use an Apple Silicon Mac with macOS 12 or later, zsh in Terminal, a SORACOM
  Onyx (Quectel EG25-G) and a SIM configured for LTE registration.
- Keep the repository layout intact in a writable location. The scripts load
  the [Quectel presets](../presets/quectel.toml) directly and use the
  [SORACOM Sequences](../sequences/soracom.toml) for optional traffic.
- Read the definitions and [authorization rules](../../docs/SAFETY.md#direct-send-policy)
  first. At startup, each script shows the atctl version and checks the
  operations and approvals before sending commands. The scripts pass
  `--yes --allow-unknown` for some scan and setup commands. In versions
  that treat this as additional permission, the same arguments work when
  atctl recognizes those operations. You will not receive a separate atctl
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

Check that `command -v atctl` points to `target/debug/atctl` in this checkout.

Insert the SIM and connect the Onyx. If macOS requests USB access, check the
device name. Close other apps using the modem and wait for LTE idle mode.

```zsh
atctl --version
atctl devices
```

Look for manufacturer Quectel and product `EG25-G`. The scripts select a
single match automatically. If several match or USB numbers change, append
`--bus NUMBER --address NUMBER` to each script invocation using the numbers
on the target's row. If the modem is missing, check the connection and macOS
permissions, then rerun `atctl devices`. Use `atctl devices --all-usb` to
[check USB visibility](../../docs/TROUBLESHOOTING.md#usb-modem-is-not-visible-in-the-usb-tree).

### 2. Set the recording folder and working directory

Run these two lines from the repository root and use the same terminal for
the remaining steps. In this example, the scripts create `measurements/site-a`
next to the repository. Start with an empty folder for each site and reuse it
for that site. Its name becomes the site label, so avoid personal names and addresses.

To select either folder in Finder, replace the corresponding line in the example.

- Line 1 sets the recording folder. Type `records=` with no trailing space,
  drag the recording folder into Terminal and press Return.
- Line 2 changes to the script folder. Type `cd ` with a trailing space,
  drag `examples/compare-lte-signals-by-carrier` into Terminal and press Return.

```zsh
records="$PWD/../measurements/site-a"
cd examples/compare-lte-signals-by-carrier
```

All three scripts use `caffeinate -di` while running to prevent display sleep
and idle system sleep. Keep the lid open on a MacBook.

### 3. Choose a measurement method

Choose one method. You can start a series without running a single scan first.

| Goal | Method |
|---|---|
| Check current signal conditions | [Take one measurement](#take-one-measurement) |
| Compare changes and stability over time | [Record a series](#record-a-series) |

For either method, the script checks the modem response, model, automatic
network mode (`nwscanmode=0`) and idle state (`NOCONN`). It selects all LTE bands for
scanning if needed and enables RSSI output once at startup. If setup fails,
the script stops before scanning. If a cell lacks RSSI after setup, the
script still records its signal strength and quality. The settings stay in
place when the script exits. See
[scan settings and RSSI](../../docs/PRESETS.md#include-rssi-in-quectel-lte-scans).

#### Take one measurement

Run the following command in the terminal from
[step 2](#2-set-the-recording-folder-and-working-directory).

```zsh
./record-lte-signals --output-dir "$records"
```

When the script reports the saved file and cell count, continue to step 4
to filter by SIM or go straight to [step 5](#5-open-the-recordings).

#### Record a series

In the terminal from [step 2](#2-set-the-recording-folder-and-working-directory),
choose an interval and duration in seconds. The example
below schedules seven scans five minutes apart, including the start and end
of a 30-minute period. Press Control+C to stop early.

```zsh
./record-lte-signals --output-dir "$records" \
  --interval-seconds 300 --duration-seconds 1800
```

To enter the timing at the prompts instead, run these three lines **one at
a time**. For each of the first two lines, enter a positive whole number of
seconds when prompted.

```zsh
read 'interval?Measurement interval (seconds): '
read 'duration?Recording duration (seconds): '
./record-lte-signals --output-dir "$records" --interval-seconds "$interval" --duration-seconds "$duration"
```

While waiting, check the number of successful scans, the next regular scan
time and position, the next communication time if any, and the planned end.
The last reply may arrive later. **測定条件** shows the actual first scan
start and last scan finish alongside the configured schedule. **電波測定結果**
counts successes, missing measurements, failures, skipped scans and
unverified results. Regular slots remaining at an early stop appear separately
and do not count as skipped. To compare without filtering by SIM, go to
[step 5](#5-open-the-recordings).

### 4. Filter by the SIM's operator list (optional)

To narrow the comparison to networks available or current at query time,
run this command after scanning in the same terminal with the same recording
folder. Repeat this step after changing SIMs.

```zsh
./record-operator-list --output-dir "$records"
```

After the SIM check, the script shows the expected wait. **[成功] 事業者一覧の取得**
reports rows by radio technology. **[完了]** gives the elapsed time through
saving and the output file. Filtering leaves the measurements unchanged.

### 5. Open the recordings

1. In Finder, open `examples/compare-lte-signals-by-carrier/compare-lte-signals.html`
   or return to the viewer tab if it is already open.
2. If the samples are still open, choose **記録を管理** (Manage records)
   and **すべて外す** (Remove all). This leaves the files on your Mac intact.
3. Drop the recording folder from step 2 (`measurements/site-a` in the
   example) onto the page. For one day, drop just the date folder. Include
   the operator list with the scans if you want to filter by SIM. You can
   drop files and folders together. If a folder fails to load, follow the
   message and retry with **フォルダーを選択…** (Select folder) or
   **フォルダーを追加…** (Add folder). Records that loaded successfully stay open.
4. Check the counts for **測定記録** (Measurements) and **事業者一覧**
   (Operator lists) at the top of the page. One scan shows one point per
   observed network.

Reopen the folder after collecting more records. Use **ファイルを追加…**
(Add files), **フォルダーを追加…** (Add folder) or drop more records anywhere
on the page. With several lists, choose the query under **比較に使う事業者一覧**.
Inspecting or saving another query in **事業者一覧の照会結果** leaves that
selection unchanged. You can open a list alone to inspect and save it.
Opening scans alone lets you compare all observed networks.

## Read and export the results

1. Under **比較条件**, select one site if several are present. Check **期間・時間帯**
   (Date and time range). The date range includes the last day. The daily
   time range excludes the end time. When scan ranges differ, use
   **走査対象のLTEバンド** to select one LTE band mask (`lte_mask`).
   Unknown masks form a separate group. **条件をリセット** restores the
   full period, all masks and the initial network filter at that site.
   With several operator lists, choose one in
   **比較に使う事業者一覧**. Inspecting or saving another query under
   **事業者一覧の照会結果** leaves the active filter intact. A list alone can
   also be inspected and saved.
2. Under **キャリア別の比較**, compare observation counts, strength (RSRP)
   and quality (RSRQ). **5/5** means that all five successful
   scans yielded a representative value for that network. One observation
   cannot show variability. Use median RSRP for typical reception, **P10**
   for weaker reception and the minimum for rare drops. P10 is the 10th
   percentile of the observed values, computed by
   [linear interpolation (R7)](https://www.itl.nist.gov/div898/handbook/prc/section2/prc262.htm).
   The viewer takes the strongest eligible,
   unbarred cell (CBA=0) per PLMN per scan and the median RSRQ of tied
   strongest cells. The quality range below the table includes all tied
   strongest cells. The same section shows the time of weakest reception
   and the number of scans with only barred cells.
3. Under **電波の推移**, see how other networks performed when one weakened.
   Each metric uses a common scale. Missing observations break the line.
   - Two to four observed networks start together in **重ねて比較** (Overlay).
     Five or more start in **個別に表示** (Individual charts). Switch to
     **重ねて比較** and check the networks you want. Use the PLMN to tell
     identical names apart. There is no selection limit. These choices leave
     filters and exports unchanged. A single network gets an individual chart.
   - Follow the connectors to read names when line ends are close together.
     A network without a value at the final scan has no end label. On narrow
     screens, check the list above the chart and the table below for names.
   - Networks with identical readings can look like a single line. Look above
     the chart for a match across the whole period or a single shared segment.
     For multiple segments, select a scan to see the relevant intervals
     beside the table. A match at just one scan is shown there too.
     Switch to **個別に表示** to see each checked network on the same scale
     in its own chart.
   - Click or tap the chart to pin a scan. The table below shows the values
     at the vertical line. Use the left and right arrow keys on the chart or
     **前の測定** and **次の測定** to step between scans. The same scan stays
     selected when you change metrics or return from individual charts.
     With two networks checked, use
     **この2つのネットワークを詳しく比較** to open their detailed comparison.
   - The horizontal axis starts in **測定終了時刻** (Scan finish time).
     For multiple scans from one run with known start times, **経過時間**
     shows elapsed time since the first loaded scan in that run started.
     Filtering the period keeps this origin. Filters and hourly and daily
     summaries still use finish times.
   - Choose **元データ** in the table to inspect the cells for that scan and
     network. On individual charts, click a point or focus it and press
     Enter or Space. You can also follow the weakest time in the details.
     **比較に戻る** returns to your place.
4. Under **詳細な比較**, explore how the results vary at your site.
   - **同じ測定で2つのネットワークを比較** uses scans with observations for
     both networks. For strength and quality, check how often each network
     led, the median margin in dB when it led, and how often they tied.
     In the joint table, rows show which network was stronger and columns
     show which had higher quality.
   - **特定の周波数を観測した回としなかった回を比較** groups scans by
     whether the selected network had an eligible cell at a given downlink
     frequency. Compare strength across the entire network in each group.
     A frequency shared by several bands counts once per scan. Scans
     with an indeterminate result are excluded. Select a second network
     to limit the analysis to shared scans. For multiple dates, check the
     daily breakdown of scans without the frequency.
   - **時間帯別・日別の比較** groups successful scans by local hour across
     dates or by day using the recorded finish time. Undated scans are
     excluded. Use **周波数帯別の比較** for strength and quality by band.
5. Check **保存対象** (Rows to save) before saving CSV, TSV or JSON from
   the network, band, operator or source table. All matching pages are
   included. Band and source filters apply only to their respective tables.
   Select source rows by scan finish time and network. The exported
   `cycle` numbers all scans loaded for the site. The source table's
   **通信方式** column and the exported `rat` field preserve `4G`, the
   value that `AT+QOPS` returns for LTE. P10 and the paired,
   frequency-presence, hourly and daily breakdowns are available on
   screen only. The saved columns stay the same.

Radio measurements alone cannot establish whether a network will accept the
SIM or what throughput it will deliver. Dated folders contain `lte-scan-*.json`,
`operator-scan-*.json` and `lte-gap-*.json` for skipped or unverified scans.
`collection-events.log` records progress. The `atctl/` folder contains masked
history and logs. Review site labels, cell IDs and file paths before sharing.

### When the viewer excludes cells from a comparison

The viewer excludes a cell when **RSRP, RSRQ and RSSI are all recorded as
zero**. For example, among 0, −93 and −96 dBm for the same network and scan,
0 dBm is the maximum. If the first cell has three zeros, the strongest remaining
reading is −93 dBm. A zero RSRQ alone or an absent RSSI does not trigger this rule.

When affected rows exist, the link below the comparison opens those rows.
The source table explains the reason once. A **※** column marks affected
rows only when mixed with other rows. Choose **該当する○行を表示** to inspect
just those rows within the current source filters. **絞り込みを解除** restores
all rows for the comparison. Source CSV, TSV and JSON exports retain the
original values and columns of all matching rows without the annotation.

The same rule applies to network and band comparisons, paired scans, charts
and comparison exports. A scan with no remaining candidate for a network
leaves a gap in that network's chart and contributes no observation. It still
counts as a successful scan. The access restriction (CBA) is checked separately.

Open **判定方法と参考資料** for the following sources.

- [Quectel AT Commands Manual §6.15](https://forums.quectel.com/uploads/short-url/w8Y0o7voqL5apyCaZtpszM0up1D.pdf#page=101) shows −74 dBm RSRP with 0 dB RSRQ. The [example with RSSI](https://forums.quectel.com/uploads/short-url/w8Y0o7voqL5apyCaZtpszM0up1D.pdf#page=102) puts RSSI immediately before the final CBA field.
- [3GPP TS 36.133 V19.6.0 §9.1.4](https://www.etsi.org/deliver/etsi_ts/136100_136199/136133/19.06.00_60/ts_136133v190600p.pdf#page=826) defines an LTE RSRP reporting range of −156 to −44 dBm.

The viewer applies this rule to avoid overstating signal strength. These
references do not establish why the three zeros occurred or whether the
device was out of coverage.

## Read the terminal output

Read each event from left to right as **time → [state] → operation → details**.
Check the selected device and recording directory first. The scripts run
the AT commands shown in the output. You do not need to type them.

| State | How to read it |
|---|---|
| `[準備中]`, `[情報]` | Preparation, selected target, schedule or next action |
| `[実行中]`, `[待機中]` | No input needed. Check elapsed time for an operation or time remaining until the next slot |
| `[入力待ち]` | Answer the restart prompt |
| `[確認済み]`, `[成功]` | A verified condition or a successful operation |
| `[完了]` | The task finished. Check the result, saved path and any unchecked conditions |
| `[欠測]`, `[未実行]` | A scan returned no LTE cell values, or the operation did not start |
| `[失敗]`, `[結果不明]` | Check whether the operation failed or the outcome could not be verified. Read the reason and recovery step |
| `[注意]`, `[取消]`, `[停止]` | Check whether work continues, the reason, saved results and any recovery step |

This excerpt shows a single scan. Paths are shortened in these examples.

```text
11:59:29  [実行中]    LTE全バンドの設定   AT+QOPSCFG="scancontrol",2
11:59:29  [実行中]    走査範囲の再確認    AT+QOPSCFG="scancontrol"
11:59:29  [実行中]    無線方式の再確認    AT+QCFG="nwscanmode"
11:59:29  [実行中]    待受状態の再確認    AT+QENG="servingcell"
11:59:29  [実行中]    RSSI出力の設定      AT+QOPSCFG="displayrssi",1
11:59:29  [確認済み]  測定準備            LTE全バンド・RSSI有効・待受中
11:59:30  [実行中]    電波測定            AT+QOPS
11:59:58  [成功]      電波測定            PLMN 10件・LTEセル 38行・RSSI 38/38行
11:59:58  [完了]      単発測定
          所要時間        28秒（走査から保存まで）
          保存先          /path/to/records/2026-01-15/lte-scan-….json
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

Use `--help` for usage and output guidance. The default `--progress auto`
updates elapsed time on the same line during scans, operator queries and
USB waits after a restart. Passing `--progress plain` or redirecting standard
error to a file disables per-second updates and keeps one line per event.
`NO_COLOR=1` disables colors. A narrow terminal stacks details and result fields.
`collection-events.log` includes full timestamps and the script name and
omits colors and live clock updates.

## Optional traffic during a series

By default, the script schedules no traffic. Periodic traffic can help
prevent the data session from closing due to the
[idle timeout](https://support.soracom.io/hc/en-us/articles/58765553358489-Will-My-IoT-SIM-Session-Timeout-After-a-Certain-Amount-of-Time).

To send traffic during a series, add one option from the table followed by
the interval in seconds.
Traffic uses the Onyx SIM and can incur charges.
The Sequence activates PDP context 1 if needed.

If you need to build atctl after entering `examples/compare-lte-signals-by-carrier`,
use these two lines in place of the [build command in step 1](#1-prepare-the-mac-and-modem).

```zsh
(cd ../.. && cargo build --locked) && export PATH="$PWD/../../target/debug:$PATH"
command -v atctl
```

| Option | Action |
|---|---|
| `--ping-interval-seconds` | Send four requests to `pong.soracom.io` per run |
| `--ntp-interval-seconds` | Read the time from `100.127.0.123` without setting the modem clock |
| `--dns-interval-seconds` | Check the cache setting and resolve `ntp.soracom.io` with the configured DNS servers. This leaves DNS settings unchanged and sends no NTP request |
| `--tcp-interval-seconds` | Send a numbered JSON message to [SORACOM Unified Endpoint](https://users.soracom.io/ja-jp/docs/unified-endpoint/entry-points/) at `unified.soracom.io:23080` |

This example schedules one NTP query 18 minutes after the start. For PING
or DNS, replace `--ntp-interval-seconds` with the corresponding option in
the table. Use an empty recording folder for each trial.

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

### Scan immediately after successful traffic

Add `--scan-after-send` to a series with one PING, NTP, DNS or TCP interval
to compare the first scan after each successful request with the next
scheduled scan. Omit the flag to keep only scheduled scans.

```zsh
./record-lte-signals --output-dir "$records" \
  --interval-seconds 120 --duration-seconds 1800 \
  --tcp-interval-seconds 300 --scan-after-send
```

The script checks the device, scan settings and network mode again, then
reads `AT+QENG="servingcell"` once. It runs `AT+QOPS` immediately on
[`NOCONN`](https://forums.quectel.com/uploads/short-url/w8Y0o7voqL5apyCaZtpszM0up1D.pdf#page=107).
If idle mode is unconfirmed, it records a skipped scan and stops without
retrying. An all-lost PING does not trigger a scan. An unverified exchange
stops the series. The script counts consecutive `OK`-only replies across
scheduled and post-send scans and stops at the `--stop-after-empty` limit.

The example schedules 16 regular scans and up to five extra scans. At
minutes 10 and 20 the regular scan goes first. No send starts at minute 30.
Successful extra scans add to the total without advancing the regular
scan number or resetting either schedule. In this example, if every scan
succeeds, **電波測定結果** shows 16 regular scans (予定時刻ごと), five
post-communication scans (通信成功ごと) and 21 total (合計) under the same
outcome columns. **通信結果** counts the five TCP exchanges separately.

All scans use `lte-scan-YYYYMMDD-HHMMSS-<uuid>.json` in the same dated
folder. Open the folder to compare all measurements, including earlier
filenames. To trace a scan after communication, check the time and saved
path in `collection-events.log`. Its `scheduled_at` marks the return of the
communication command. Compare it with `started_at` for the delay until the scan.

### Read communication results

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
12:30:08  [成功]      TCP通信             確認応答受信・送信番号2・19バイト・切断済み
          使用コマンド    AT+QIACT?　AT+QIOPEN　AT+QISEND　AT+QIRD　AT+QICLOSE
```

**通信結果** uses the columns 実行, 成功, 失敗 and 結果不明. The attempt count
is the sum of successes, confirmed failures (`[失敗]`) and unverified
exchanges (`[結果不明]`). A verified all-lost
PING counts as a failure. Regular scans continue without a post-send scan.
A confirmed Sequence error or an unverifiable exchange stops the series.
Check the masked log before resuming. **完了未確認** means the listed commands
alone cannot establish delivery.

The first request is due after the specified interval. Scans take priority
when both are due. No new request starts at or after the end time. DNS can
return a cached result without sending any traffic. Without other traffic,
a gap at least as long as the idle timeout may allow the session to expire
before the next request. If you know the timeout, choose a shorter interval.
The script uses the specified interval even when the timeout is unknown.

Check `collection-events.log` for request times, results and the scans before
and after each request. For DNS it also records the cache setting, address
count and TTL. If a scan includes a traffic reply, the script marks the
scan as unverified and stops. The viewer excludes its readings from the
comparison table, charts and source rows.

## If a scan returns no measurements

For example, a failed idle check identifies the command and tells you to
end other traffic and wait for stable registration. The scan did not run.

```text
12:35:00  [失敗]      待受状態の確認      AT+QENG="servingcell"
          状況            待受状態を確認できません
          対処            通信を終了し、登録が安定してから再開してください。
          マスク済みログ  /path/to/records/atctl/logs
12:35:00  [未実行]    電波測定            測定準備で停止しました。
```

| Display | Meaning |
|---|---|
| 欠測 | The response contained no LTE cell measurements |
| 失敗 or タイムアウト | The scan failed or timed out. The viewer breaks down 失敗 into エラー and タイムアウト |
| 未実行 | Timing or a pre-scan condition prevented the scan |
| 結果不明 | The response could not be matched to the scan, including mixed traffic replies |

**When `AT+QOPS` returns only `OK` on the Onyx**

- The cause is unknown.
- The trigger is also unknown.
- A user reported [a similar issue with another module, the EG91-NAXD](https://forums.quectel.com/t/qops-stops-working-on-eg91-naxd/31076) on the Quectel forum.
- Try restarting the modem. In tests on the Onyx, `AT+QOPS` returned measurements again after a restart. It is unclear whether restarting the modem is the best way to resolve the issue.

By default, a series stops the first time `AT+QOPS` returns only `OK`.
Use `--stop-after-empty` to change how many consecutive `OK`-only replies
stop the series. Timeouts and unverified results also stop the series.
Records collected so far remain on disk. Check `collection-events.log`
and `atctl/logs/` for the idle state, settings and errors.

The script never restarts the modem automatically.
To restart manually, stop recording first. A restart interrupts connectivity.

```zsh
./restart-modem --output-dir "$records"
```

Check the target. At `再起動しますか？ [y/N]`, enter `y` or `yes` and press
Return to restart once. To cancel, press Return with no input or enter
`n` or `no` and press Return. Answers are case-insensitive. Other input
repeats the prompt. Control+C also cancels at the prompt. Cancellation
leaves the restart request unsent. After approval, look for these events.

```text
19:18:50  [確認済み]  再起動要求の受付
19:18:50  [待機中]    USB切断
19:18:58  [確認済み]  USB切断
19:18:58  [待機中]    USB再検出
19:19:11  [確認済み]  USB再検出           Onyx候補（bus=1 address=4）
19:19:11  [完了]      再起動手順
          確認済み        再起動要求の受付・USB切断・USB再検出
          未確認          LTEの復帰
          記録先          /path/to/records/collection-events.log
```

Completion covers the accepted request and USB checks. LTE readiness is
still unconfirmed. Verify the device and wait for LTE idle mode before
starting a single scan or a series. The suggested single scan is optional.
If interrupted after submission or acceptance is unknown, check USB and
the logs before considering another request.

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
