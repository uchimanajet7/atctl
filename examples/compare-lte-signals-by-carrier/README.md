# Compare 4G (LTE) signals by carrier using SORACOM Onyx

[日本語](README-ja.md) · [Back to atctl](../../README.md)

## What the example shows

Compare the strength, quality and variation of the LTE signals the Onyx
receives at a planned installation site. Use the results to choose which
carriers to try with your device. Scanning does not switch or lock the
modem to a carrier.

- **To record signals**, check [what you need](#what-you-need-to-record-signals)
  and [measure at your site](#measure-at-your-site).
- **If you already have recordings**, open the [viewer](compare-lte-signals.html),
  drop the files or folder onto the page and
  [compare carriers using your measurements](#compare-carriers-using-your-measurements).
  The SIM operator list is optional.

To compare saved recordings, you only need the HTML file and a browser with
JavaScript enabled. The viewer is in Japanese and processes the files locally
without a server, atctl, Node.js or a SIM. Keep [favicon.svg](favicon.svg)
beside the HTML for the tab and heading icons.

When no records are open, **Onyxで測定する手順** under **測定記録がない場合**
opens the [Japanese guide](README-ja.md) in a new tab. This section disappears
when records load and returns when you remove the last one.

## What you need to record signals

- An Apple Silicon Mac running macOS 12 or later, zsh in Terminal and atctl.
- A SORACOM Onyx (Quectel EG25-G) and a SIM configured for LTE registration.
- The [atctl source tree](https://github.com/uchimanajet7/atctl). If you
  choose **Code → Download ZIP**, extract the archive.

## Measure at your site

### 1. Prepare the Mac and modem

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

Insert the SIM and connect the Onyx. If macOS requests USB access, check the
device name. Close other apps using the modem and wait for LTE idle mode.

```zsh
atctl --version
atctl devices
```

Look for manufacturer Quectel and product `EG25-G`. The scripts select a
single match automatically and reuse the address confirmed in `restart-modem`
for the same recording folder. If several devices match or an unconfirmed
address or path change stops the script, verify the device and append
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
| Compare changes during the hours you plan to use the device | [Record a series](#record-a-series) |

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
2. Drop the recording folder from step 2 (`measurements/site-a` in the
   example) anywhere on the page. You can also use **フォルダーを選択…** (Select folder)
   or **ファイルを選択…** (Select files) to open a folder or multiple JSON files.
   If the browser asks for confirmation, check the folder name before proceeding.
   For one day, drop just the date folder. Include the operator list
   with the scans if you want to filter by SIM. You can
   drop files and folders together. If a folder fails to load, follow the
   message and retry with **フォルダーを選択…** (Select folder) or
   **フォルダーを追加…** (Add folder). Records that loaded successfully stay open.
3. Check the counts for **測定記録** (Measurements) and **事業者一覧**
   (Operator lists) at the top of the page. One scan shows one point per
   observed network.

Reopen the folder after collecting more records. Use **ファイルを追加…**
(Add files), **フォルダーを追加…** (Add folder) or drop more records anywhere
on the page. To replace the recordings, choose **記録を管理** (Manage records)
and **すべて外す** (Remove all). The files stay on your Mac.

## Compare carriers using your measurements

1. Under **比較条件** (Comparison filters), select one site if several are
   present. Check **期間・時間帯** (Date and time range).
   The date range includes the last day. The daily
   time range excludes the end time. When scan ranges differ, use
   **走査対象のLTEバンド** to select one LTE band mask (`lte_mask`).
   Unknown masks form a separate group. **条件をリセット** restores the
   full period, all masks and the initial network filter at that site.
   - Scans alone show all observed networks. With one operator list,
     **比較対象** (Networks to compare) starts at **照会時に利用可能または登録中**
     (Available or registered at query time). With several lists, select
     a query under **比較に使う事業者一覧**.
   - Choose **事業者一覧に掲載されたすべて（禁止・不明を含む）** to compare
     all LTE networks on the selected list, including those marked
     **禁止** (Forbidden) or **不明** (Unknown).
   - Choose **測定で見つかったすべて** (All networks seen in scans) to
     include networks missing from the list. A detected network may be
     unavailable to your SIM. Use **一覧を確認** (View list) to check the query and
     **比較条件に戻る** to return. Inspecting or saving another query under
     **事業者一覧の照会結果** leaves the active filter intact. You can also
     open a list alone to inspect and save it.
2. Under **キャリア別の比較**, check how often the Onyx observed each
   network during those hours. **記録日数** counts distinct scan finish dates.
   **5/5** means all five successful scans yielded a comparable value for
   that network. Multiple cells in one scan count as one observation.
   One observation cannot show variability.

   The table lists the highest median signal strength (RSRP) first. Use
   the median to compare typical reception. If weak periods matter more,
   compare **P10**, the 10th percentile of the observed values, computed
   by [linear interpolation (R7)](https://www.itl.nist.gov/div898/handbook/prc/section2/prc262.htm).
   Check the minimum for the weakest reading. Higher values are better
   for both strength and quality (RSRQ). For example, −80 dBm is stronger
   than −90 dBm.

   The viewer takes the strongest eligible, unbarred cell (CBA=0)
   per PLMN per scan and the median RSRQ of tied
   strongest cells. The quality range below the table includes all tied
   strongest cells. The same section shows the time of weakest reception
   and the number of scans with only barred cells.
3. Under **電波の推移** (Signal trends), see how other networks performed
   when one weakened.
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
     **前の測定** (Previous scan) and **次の測定** (Next scan) to step between
     scans. The same scan stays selected when you switch between
     **強さ（RSRP、dBm）** (Strength) and
     **品質（RSRQ、dB）** (Quality) or return from individual charts.
     With two networks checked, use
     **この2つのネットワークを詳しく比較** to open their detailed comparison.
   - The horizontal axis starts in **測定終了時刻** (Scan finish time).
     For multiple scans from one run with known start times, **経過時間**
     (Elapsed time) starts at the beginning of the first loaded scan in that run.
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

Check which bands your device supports before choosing carriers to try.
Signal strength and quality alone cannot tell you whether the device will
connect or how fast it will transfer data. At the site, use the intended
device, antenna and SIM to check that data reaches its destination during
the hours you plan to use it.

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

## Save the results

Check **保存対象** (Rows to save) before saving CSV, TSV or JSON from
the network, band, operator or source table. All matching pages are
included. Band and source filters apply only to their respective tables.
Select source rows by scan finish time and network. The exported
`cycle` numbers all scans loaded for the site. The source table's
**通信方式** column and the exported `rat` field preserve `4G`, the
value that `AT+QOPS` returns for LTE. P10 and the paired,
frequency-presence, hourly and daily breakdowns are available on
screen only. The saved columns stay the same.

Dated folders contain `lte-scan-*.json`,
`operator-scan-*.json` and `lte-gap-*.json` for skipped or unverified scans.
`collection-events.log` records progress. The `atctl/` folder contains masked
history and logs. Review site labels, cell IDs and file paths before sharing.

## Read the terminal output

Read each event from left to right as **time → [state] → operation → details**.
Check the selected device and recording directory first. The scripts run
the AT commands shown in the output. You do not need to type them.

| State | How to read it |
|---|---|
| `[準備中]`, `[情報]` | Preparation, selected target, schedule or next action |
| `[実行中]`, `[待機中]` | No input needed. Check elapsed time for an operation or time remaining until the next slot |
| `[入力待ち]` | Confirm the restart or, if the USB address changed, whether the same Onyx returned |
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
| Restart | `AT+CFUN=1,1` | Confirmation, acceptance, USB disconnect and rediscovery. Confirm the device if the address changes. Check LTE readiness separately |

Use `--help` for usage and output guidance. The default `--progress auto`
updates elapsed time on the same line during scans, operator queries and
USB waits after a restart. Passing `--progress plain` or redirecting standard
error to a file disables per-second updates and keeps one line per event.
`NO_COLOR=1` disables colors. A narrow terminal stacks details and result fields.
`collection-events.log` includes full timestamps and the script name and
omits colors and live clock updates.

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
To carry over a changed USB address, the script needs `port-path` in
`atctl devices` before and after the restart. If your installed atctl lacks
port path support, see [Use atctl from this checkout](#use-atctl-from-this-checkout).

```zsh
./restart-modem --output-dir "$records"
```

Check the target. At `再起動しますか？ [y/N]`, enter `y` or `yes` and press
Return to restart once. To cancel, press Return with no input or enter
`n` or `no` and press Return. Answers are case-insensitive. Other input
repeats the prompt. Control+C also cancels at the prompt. Cancellation
leaves the restart request unsent.

**Only if the USB address changes**, a second prompt asks whether the Onyx
rediscovered on the same bus and USB connection (`port-path`) is the same
unit. Another device can use that port. Enter `y` or `yes` only if you can
confirm the Onyx has not been swapped. In this example the address changed
from `1:4` to `1:3` and the operator confirmed the device.

```text
19:18:50  [確認済み]  再起動要求の受付
19:18:50  [待機中]    USB切断
19:18:58  [確認済み]  USB切断
19:18:58  [待機中]    USB再検出
19:19:11  [確認済み]  USB再検出           Onyx候補（bus=1 address=3）
          USB番号         1:4 → 1:3
          USB接続経路     2.11.3
          操作            機器を差し替えていない場合だけ y で新しい番号を保存します。
19:19:11  [入力待ち]  再起動前と同じOnyxですか？ [y/N] y
19:19:14  [確認済み]  対象機器            新しいUSB番号（1:3）を保存しました。
19:19:14  [完了]      再起動手順
          確認済み        再起動要求の受付・USB切断・USB再検出
          未確認          LTEの復帰
          記録先          /path/to/records/collection-events.log
```

The restart script sends no AT commands to the returning candidate. After
confirmation it rechecks USB before saving the address. If the address is
unchanged, there is no second prompt. Check that the same Onyx is connected.
**After completion**,
wait for LTE idle mode and use the same `--output-dir "$records"` for an
operator list, a single scan or a series. With one matching device you can
omit the USB arguments. The suggested single scan is optional.

At the second prompt, pressing Return alone or entering `n` or `no` leaves
the accepted restart in effect and the new address unsaved. The script
also stops if it cannot match a changed address to the previous port path
or identify a single candidate. If interrupted after submission or acceptance
is unknown, do not resubmit the request. Check the logs and `atctl devices`.
Once you identify the device, you can specify `--bus NUMBER --address NUMBER`
when listing operators or scanning.

## Optional traffic during a series

By default, the script schedules no traffic. Periodic traffic can help
prevent the data session from closing due to the
[idle timeout](https://support.soracom.io/hc/en-us/articles/58765553358489-Will-My-IoT-SIM-Session-Timeout-After-a-Certain-Amount-of-Time).

To send traffic during a series, add one option from the table followed by
the interval in seconds.
Traffic uses the Onyx SIM and can incur charges.
The Sequence activates PDP context 1 if needed.

Optional traffic requires an atctl build that can receive complete replies
across multiple reads. If the installed release lacks that support,
see [Use atctl from this checkout](#use-atctl-from-this-checkout).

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

## Other options

| Setting | Purpose |
|---|---|
| `--stop-after-empty COUNT` | Stop a series after this many consecutive `OK`-only replies. Defaults to 1 |
| `--progress plain` | Turn off per-second progress updates in all three scripts. Defaults to `auto` |
| `NO_COLOR=1` | Prefix a command with this variable to disable terminal colors |
| `--bus NUMBER --address NUMBER` | Select the device verified in `atctl devices` for any of the three scripts |
| `--interface NUMBER --bulk-in 0xNN --bulk-out 0xNN` | Override USB interface 2 and its detected endpoints. Supply all three together |
| `--help` | Print usage for the selected script |

Use positive integer seconds and counts. Specify `--interval-seconds` and
`--duration-seconds` together.

## Use atctl from this checkout

Set up the [build tools](../../docs/DEVELOPMENT.md#required-tools-and-libraries)
and run these commands from the directory you entered in
[step 2](#2-set-the-recording-folder-and-working-directory).
Check that `command -v atctl` points to `target/debug/atctl` in this checkout.

```zsh
(cd ../.. && cargo build --locked) && export PATH="$PWD/../../target/debug:$PATH"
command -v atctl
```

## References

- [Quectel AT Commands Manual, sections 6.14–6.15 on scan settings and results](https://forums.quectel.com/uploads/short-url/w8Y0o7voqL5apyCaZtpszM0up1D.pdf#page=98)
- [3GPP TS 36.214 on physical layer measurements](https://www.etsi.org/deliver/etsi_ts/136200_136299/136214/15.05.00_60/ts_136214v150500p.pdf#page=11)
- [3GPP TS 36.101 on bands and channel numbers](https://www.etsi.org/deliver/etsi_ts/136100_136199/136101/18.09.00_60/ts_136101v180900p.pdf#page=194)
- [SORACOM endpoints](https://users.soracom.io/ja-jp/docs/air/endpoints/) · [Operator selection](https://docs.soracom.io/en/developers/at-commands#operator-selection)
