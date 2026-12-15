# Changelog

Notable changes to `atctl` are documented here for users and source builders.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/2.0.0/).

## Unreleased

### Added

- [Compare LTE signals by carrier](examples/compare-lte-signals-by-carrier/README.md)
  with a local HTML viewer and synthetic records, or collect your own scans
  on a Mac with SORACOM Onyx. The source example supports optional
  [periodic PING, NTP, DNS or numbered TCP messages](examples/compare-lte-signals-by-carrier/README.md#optional-traffic-during-a-series)
  during a series.
- [Include or omit RSSI in Quectel LTE scans](docs/PRESETS.md#include-rssi-in-quectel-lte-scans)
  with the independent `band-scan-rssi-on-quectel` and
  `band-scan-rssi-off-quectel` file presets.
- Read the modem's real-time clock with the built-in `modem-clock` preset.
- Check whether DNS caching is enabled with [`dns-cache-quectel`](docs/PRESETS.md#check-the-dns-cache-setting)
  in `examples/presets/quectel.toml`.
- Load `examples/presets/quectel.toml` to inspect DNS servers for PDP context 1,
  explicitly set a Cloudflare/Google pair, or read the last TCP/IP error.
  See [DNS and clock checks](docs/PRESETS.md#dns-and-clock-checks) before changing DNS.

### Changed

- `AT+CCLK?` is now a known read and needs no confirmation. Existing scripts
  using `--yes --allow-unknown` can keep both flags.
- `send`, `preset run`, and `sequence run` now accept `--yes --allow-unknown`
  for known operations too. **The pair now approves known state changes,
  including restarts.** Check scripts that relied on rejection before running
  them. See the [approval table](docs/SAFETY.md#direct-send-policy).

### Fixed

- Quectel and SORACOM ping, NTP and DNS Sequences now wait for the final
  counters, full timestamp or all reported addresses across USB reads. This
  keeps delayed replies out of the next command in the CLI and TUI.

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
