# Changelog

All notable changes to this project are documented here.
The format follows [Keep a Changelog](https://keepachangelog.com/) and [Semantic Versioning](https://semver.org/).

## [2.0.0] - 2026-12-04

### Added
- Command line options: `--help`, `--version`, `--yes`, `--dry-run`, `--serial`, `--no-reboot`,
  `--profile`, `--only`, `--skip`, `--verbose`, `--log`, `--no-color`.
- `--doctor`: diagnostics (device, root manager, app versions, GSF ID, SSAID file).
- Automatic backup of the GSF database and `settings_ssaid.xml` before cleaning, plus
  `--backup`, `--no-backup`, `--backup-only` and `--restore`.
- `--ssaid PKG|all`: new per-app Android ID (supports binary ABX XML on Android 12+).
- GSF ID shown before cleaning and, with `--wait`, after the reboot.
- `--no-root`: partial clean (`pm clear` only) on devices without root.
- Device selection when several devices are connected, and `$ANDROID_SERIAL` support.
- Android version check, with a warning outside Android 14–16.
- Exit codes: 0 ok, 1 error, 2 bad usage, 3 a step failed.
- Test suite (bats + fake adb), ShellCheck and GitHub Actions CI on Linux and macOS.
- MIT license, Spanish README, issue templates.
- Branded CLI: ASCII logo, tagline, author and repo link, section icons, brand colors.
  A plain one-line header is shown when the output is not a terminal.

### Changed
- Each step now checks its real result instead of always printing "✓".
- Root is checked before starting; `su -c` commands are quoted so they also work with KernelSU and APatch.
- Packages that are not installed are skipped instead of failing silently.
- Colors and emojis only appear on a terminal (`NO_COLOR` is respected).
- Shorter run time: the decorative pauses were removed.

### Removed
- `settings delete secure android_id / advertising_id / bluetooth_address`: these have no real
  effect on Android 8+. Replaced by `--ssaid` and the Play Services clean.
- `pm clear com.google.android.gms.setup`: the package does not exist on most devices.

## [1.0.0] - 2025-10

- First release.
