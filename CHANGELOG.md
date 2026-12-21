# Changelog

Notable changes to `atctl` are documented here for users and source builders.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/2.0.0/).

## 0.5.0 - 2026-12-21

### Added

- `atctl devices` (including `--all-usb`) and `atctl inspect` now show the
  [USB port path](https://github.com/uchimanajet7/atctl/blob/v0.5.0/docs/TROUBLESHOOTING.md#list-devices-through-libusb)
  as `port-path` when available. Use it with the bus number to find the same
  connection after a USB address change. Different modems can use that port.
- Overlay signal strength (RSRP) or quality (RSRQ) for selected networks
  in the [LTE comparison viewer](https://github.com/uchimanajet7/atctl/blob/v0.5.0/examples/compare-lte-signals-by-carrier/README.md#compare-carriers-using-your-measurements)
  included in the source tree.
  Labels and overlap notices identify networks even when their lines coincide.
- Pin a scan to compare readings across networks and open the underlying
  cells. For scans from one run with known start times, switch between
  scan finish time and elapsed time.
- Compare weaker readings using the 10th percentile (P10) of RSRP alongside
  the median and minimum. Break down reception by local hour or date.
- For two networks observed in the same scans, compare the median margin
  in dB when each network led in strength or quality. See how often the
  stronger signal also had better quality.
- Filter recordings by LTE band mask to compare scans covering the same
  bands. Compare a network's signal strength between scans that detected
  a selected downlink frequency and those that did not.

### Changed

- The LTE viewer opens with overlaid trends for two to four observed
  networks and individual charts for five or more. You can overlay any
  number of networks without changing the comparison filters or exports.
- The Onyx example now directs users to record signals at the installation
  site and identifies fictional recordings in the site name.
- Scan progress and network labels now use LTE. Recordings, source rows
  and the exported `rat` field retain the modem's original `4G` value.

### Fixed

- If the Onyx returns with a new USB address after a
  [restart](https://github.com/uchimanajet7/atctl/blob/v0.5.0/examples/compare-lte-signals-by-carrier/README.md#if-a-scan-returns-no-measurements),
  the example's `restart-modem` script can now update the address saved in
  the recording folder. It requires a single match on the same bus and
  port path, your confirmation that it is the same Onyx and a final USB
  check. With one matching device, `record-operator-list` and
  `record-lte-signals` can then use the same folder without `--bus` or
  `--address`.

## 0.4.0 - 2026-12-16

### Added

- Read the modem's real-time clock without a network request using the
  built-in `modem-clock` preset (`AT+CCLK?`).
- Resolve a hostname with the selected PDP context's DNS servers in the CLI
  or TUI. The [Quectel and SORACOM Sequence files](https://github.com/uchimanajet7/atctl/blob/v0.4.0/docs/PRESETS.md#dns-and-ntp-sequences)
  provide `quectel-dns-check` for a hostname you supply and
  `soracom-dns-check` for `ntp.soracom.io`.
- Check NTP time without setting the modem clock. `quectel-ntp-check` accepts
  a host and port. `soracom-ntp-check` queries `100.127.0.123:123` directly.
- Check whether DNS caching is enabled with `dns-cache-quectel` and read
  the DNS servers for PDP context 1 with `dns-servers-cid1-quectel`.
  Both are [Quectel file presets](https://github.com/uchimanajet7/atctl/blob/v0.4.0/docs/PRESETS.md#dns-and-clock-checks).
- Set the DNS servers for context 1 to Cloudflare (`1.1.1.1`) and Google
  (`8.8.8.8`) with the separate `set-dns-cloudflare-google-cid1-quectel` preset.
- Read the [last Quectel TCP/IP error](https://github.com/uchimanajet7/atctl/blob/v0.4.0/docs/TROUBLESHOOTING.md#quectel-tcpip-errors)
  with `tcpip-last-error-quectel` before sending another TCP/IP command.
- [Include or omit RSSI in subsequent Quectel LTE scans](https://github.com/uchimanajet7/atctl/blob/v0.4.0/docs/PRESETS.md#include-rssi-in-quectel-lte-scans)
  with the separate `band-scan-rssi-on-quectel` and
  `band-scan-rssi-off-quectel` file presets.
- [Compare LTE signals by carrier](https://github.com/uchimanajet7/atctl/blob/v0.4.0/examples/compare-lte-signals-by-carrier/README.md)
  in a local HTML viewer with synthetic samples or your own recordings.
  Compare strength and quality by time and frequency band, filter by the
  SIM's operator list and export CSV, TSV or JSON.
- With SORACOM Onyx on macOS, use the example scripts in the source tree
  to record one scan or a series (`record-lte-signals`) and optionally
  save the SIM's operator list (`record-operator-list`).
- During a series, `record-lte-signals` can send
  [periodic PING, NTP, DNS or numbered TCP messages](https://github.com/uchimanajet7/atctl/blob/v0.4.0/examples/compare-lte-signals-by-carrier/README.md#optional-traffic-during-a-series).
  Add `--scan-after-send` to scan as soon as the modem confirms it is idle
  after each successful exchange, keeping the regular schedule.
- `record-lte-signals` counts an `AT+QOPS` reply containing only `OK` as a
  missing measurement and stops the series after one by default. Use
  `--stop-after-empty` to set the consecutive limit. Restarting the modem
  requires a separate `restart-modem` command and confirmation.

### Changed

- **Breaking:** Scripts that relied on `--yes --allow-unknown` rejecting
  known operations must now check the intended operation before passing
  both flags. In `send`, `preset run` and `sequence run`, the pair also
  [approves known state changes](https://github.com/uchimanajet7/atctl/blob/v0.4.0/docs/SAFETY.md#direct-send-policy),
  including modem restarts. `--allow-unknown` still requires `--yes`.
- `AT+CCLK?` is now a known read and needs no confirmation in the CLI, TUI
  or PTY bridge. Scripts already using `--yes --allow-unknown` for this
  query can keep both flags.

### Fixed

- In the CLI and TUI, the Quectel and SORACOM Sequences now wait for full
  results even when USB delivers them in parts. PING checks require final
  counters with at least one reply, NTP checks require a complete timestamp
  and DNS checks wait for every reported address.

## 0.3.1 - 2026-12-13

### Changed

- `send`, `preset run`, and `sequence run` now show the execution review and
  any file source notice only at an interactive confirmation prompt. Runs
  approved with `--yes` and those that need no confirmation still report
  results and errors. `--json` retains `execution_review`.

### Fixed

- For Sequences loaded from files, the TUI now shows the source, file path,
  and a reminder to review the definition before you type `run` or `unknown`.

## 0.3.0 - 2026-12-12

### Added

- Load `examples/presets/quectel.toml` to use four new Quectel band scan
  presets. `band-scan-config-quectel` reads the scan settings,
  `band-scan-lte-quectel` selects LTE, `band-scan-all-quectel` selects all
  2G/3G/4G bands, and `band-scan-quectel` runs the scan.

### Changed

- `send`, `preset run`, and `sequence run` now skip the console review when
  `--yes --allow-unknown` approves an operation. Results and errors still appear.

## 0.2.1 - 2026-08-23

### Changed

- Repository development, CI, and release builds now use Rust 1.98.0. The
  minimum supported Rust version remains Rust 1.97.

## 0.2.0 - 2026-08-12

This release makes logging, Response export, execution review, and Sequence
input more explicit, and removes persistent configuration in favor of runtime
options and XDG state.

### Added

- Added `--no-log` to `send`, `preset run`, `sequence run`, and TUI startup. It
  suppresses new masked history and session logs for that invocation without
  deleting existing logs or disabling an explicitly requested raw diagnostic
  export.

### Changed

- Source builds now require Rust 1.97 or later.
- Release archives now use a versioned top-level directory and include the
  executable, the MIT license, and target-specific third-party notices.
- Normal history and session logs can now be relocated only with
  `XDG_STATE_HOME`; otherwise they remain under `~/.local/state/atctl`. The
  former persistent `log_dir` setting is no longer used.
- Sensitive-data handling is now more explicit. Default masking recognizes
  product-known phone and SMS fields and definition-declared sensitive values
  by meaning while preserving short operational values across normal output,
  JSON, TUI, PTY, history, and session logs. Raw diagnostic export warnings now
  identify the wider range of potentially sensitive data they can contain.
- TUI log actions now open selected history and session logs in Response or
  reveal them in Finder; an opened log can be copied, revealed, or closed.
- Replaced fixed-directory Response snapshots with explicit Response export.
  The TUI asks for a destination folder on every export, and `send`,
  `preset run`, and `sequence run` accept `--export-response <PATH>` without
  changing normal stdout. Exports follow foreground masking and never overwrite
  an existing file.
- Execution confirmation now uses a structured review across CLI, TUI, Presets,
  Sequences, PTY, JSON, and logs. It explains effects, handled data,
  reversibility, and possible consequences; unknown operations require
  additional explicit authorization. Copying or exporting unmasked Response
  content requires confirmation for that action.
- TUI command and Sequence lists, details, input, and confirmation flows now use
  clearer confirmation indicators, consistent `Esc` and `q` behavior,
  scrollable and wrapped content, resize-safe layouts, and actionable empty
  states.
- Sequence input now shows each value with its source, default, and hint in the
  TUI and interactive CLI. Candidate-backed `sms-message` and `pdp-context`
  values can be obtained and selected without leaving the input flow; opening
  the flow performs no hidden modem I/O, and non-interactive errors show the
  exact retry parameters.

### Removed

- Removed per-user `config.toml` support and its persistent device, profile, UI,
  and log settings. Supply device and operation options when invoking `atctl`,
  and use `XDG_STATE_HOME` to relocate normal logs.
- Removed the ineffective `preset run --continue-on-error` option. Preset
  execution accepts one preset name and runs one AT command; named multi-step
  workflows use `sequence run`.

### Fixed

- CLI Preset and Sequence lists now emit complete, reusable names without
  terminal-width truncation; TUI executable rows use one terminal-cell-aware
  name column for the current result so command and purpose previews remain
  aligned, with previews shortened before names when width is constrained.
- Corrected Quectel TCP and UDP result interpretation. TCP acknowledgement is
  reported only for an explicit zero-length `QISEND` counter query; `QIRD`
  counters, normal reads, and UDP response headers are distinguished, and
  returned buffered data remains masked.

## 0.1.0 - 2026-07-05

Initial release of `atctl`.

### Release scope

- Release target: Apple Silicon macOS (`aarch64-apple-darwin`).
- Validated hardware recorded for this release: SORACOM Onyx LTE USB Dongle
  (Quectel EG25-G).
- Normal end-user install path: Homebrew tap formula
  `brew install uchimanajet7/atctl/atctl`.
- GitHub Release archives and checksums are release/manual artifacts, not the
  normal install path.

### Added

- Added CLI and TUI AT-command execution for USB cellular modems, including
  device discovery, USB inspection, selectable targets, direct `send`, preset
  execution, Sequence execution, and PTY bridge support.
- Added safety controls for AT-command work: risk classification, explicit
  confirmations for write/dangerous actions, output masking, sensitive value
  handling, and explicit raw diagnostic export.
- Added built-in commands, repository-managed preset examples, and
  repository-managed Sequence examples for modem identity, SIM/network/PDP
  checks, SMS send/list/read/reply workflows, Quectel ping/TCP checks, and
  SORACOM ping/Unified Endpoint TCP checks.
- Added structured Sequence transcripts that separate commands, payloads, modem
  responses, decoded SMS bodies, derived analysis, success notes, and final
  results.
- Added masked history/session logging, response saving, log viewing, and TUI
  action menus for response and log artifacts.
- Added project documentation for installation, safety, preset/Sequence
  definitions, troubleshooting, development, packaging, open decisions, and
  implementation status.
- Added MIT licensing, Cargo package metadata, explicit Cargo source package
  include rules, and a source repository GitHub Release workflow for the Apple
  Silicon macOS release artifact and checksum.
