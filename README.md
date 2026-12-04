# 🧹 AAClean

> **Google Services Framework (GSF) cleaner for rooted Android 14, 15 and 16**

[![CI](https://github.com/nerdcuba/AAClean/actions/workflows/ci.yml/badge.svg)](https://github.com/nerdcuba/AAClean/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)

AAClean resets the Google identifiers of an Android device from your computer over ADB: a new **GSF ID**, fresh Google Play Services and Play Store data, and optionally a new per‑app **Android ID (SSAID)**. It is useful to fix stuck push notifications and Google Services sync errors without a factory reset.

It backs up first, so you can undo it with `--restore`.

🇪🇸 [Leer en español](README.es.md)

---

## ✨ Features

- 🔧 Clears **Google Services Framework** → new GSF ID
- 📱 Clears **Google Play Services** (this also resets the Advertising ID)
- 🏪 Clears **Google Play Store**
- 🆔 Optional new **Android ID (SSAID)** for one app or every app, with no Magisk module needed (`--ssaid`)
- 💾 **Automatic backup** before cleaning, and `--restore` to undo it
- 🩺 `--doctor`: diagnostics only, changes nothing
- 🧪 `--dry-run` to see what would happen
- 🔢 Shows the GSF ID **before and after**
- 📟 Several devices: pick one interactively or with `--serial`
- 🔓 `--no-root` for a partial clean on devices without root
- ✅ Every step shows its real result (`✓` / `✗` / `⏭`) and the exit code tells scripts what happened

## 📋 Requirements

| | |
|---|---|
| Computer | Linux, macOS, or Windows with WSL / Git Bash |
| ADB | `apt install adb` · `pacman -S android-tools` · `dnf install android-tools` · `brew install android-platform-tools` |
| sqlite3 *(optional)* | To show the GSF ID: `apt install sqlite3` (preinstalled on macOS) |
| Device | Android 14–16, **USB debugging** enabled |
| Root | **Magisk, KernelSU or APatch**, with root granted to *Shell* (`--no-root` for a partial clean) |

## 🚀 Usage

```bash
chmod +x aclean.sh
./aclean.sh                 # interactive full clean (asks you to type YES)
```

Common examples:

```bash
./aclean.sh --doctor                      # diagnostics only, changes nothing
./aclean.sh --dry-run                     # show what would be done
./aclean.sh -p notifications -y -w        # fix push notifications, no prompts, wait for boot
./aclean.sh --only vending                # clear only the Play Store
./aclean.sh --ssaid com.example.app       # new Android ID for one app
./aclean.sh --ssaid all                   # new Android ID for every app
./aclean.sh --backup-only                 # just make a backup
./aclean.sh --restore ./aaclean-backups/ABC123_20261204-101500
```

### Options

| Option | What it does |
|---|---|
| `--doctor` | Show device info, versions, GSF ID and SSAID file status. Changes nothing |
| `--backup-only` | Back up the GSF ID and SSAIDs, then exit |
| `--restore DIR` | Restore an AAClean backup and reboot |
| `-p, --profile NAME` | `full` (default: gsf, gms, vending) · `notifications` (gsf, gms) · `store` (vending) |
| `--only LIST` / `--skip LIST` | Comma-separated steps: `gsf`, `gms`, `vending` |
| `--ssaid PKG\|all` | New Android ID for one app or every app (root) |
| `-s, --serial SERIAL` | Device to use (also `$ANDROID_SERIAL`) |
| `--no-root` | Without root: only `pm clear`, no backup/SSAID/GSF ID |
| `-b, --backup DIR` | Where to save the automatic backup (default `./aaclean-backups/<serial>_<date>`) |
| `--no-backup` | Do not back up (the clean then cannot be undone) |
| `-n, --dry-run` | Show what would be done, change nothing |
| `-y, --yes` | No confirmation prompt (required when not run from a terminal) |
| `--no-reboot` | Do not reboot at the end |
| `-w, --wait` | Wait for the reboot and show the new GSF ID |
| `-v, --verbose` | Print every adb command |
| `--log FILE` | Also append the output to FILE |
| `--no-color` | No colors or emojis (also `NO_COLOR=1`) |

**Exit codes:** `0` ok · `1` error (no device, no root, ...) · `2` bad usage · `3` one or more steps failed.

## 🔍 What it does exactly

| Step | Command on the device | Effect |
|---|---|---|
| `gsf` | `pm clear com.google.android.gsf` | New **GSF ID** after the next Google check-in |
| `gms` | `pm clear com.google.android.gms` | Play Services data reset, **Advertising ID** reset |
| `vending` | `pm clear com.android.vending` | Play Store data and settings reset |
| `--ssaid PKG` | edits `/data/system/users/0/settings_ssaid.xml` | New random Android ID for that app |
| `--ssaid all` | removes the SSAID key and every entry | Android generates a new key and new IDs for every app |

Since Android 12, `settings_ssaid.xml` is stored in binary XML (ABX). AAClean converts it with the device's own `abx2xml` / `xml2abx`, edits it, checks that the result is valid and writes it back with the right owner, mode and SELinux label.

> **Why there is no "Bluetooth address" step:** older versions of this script ran `settings delete secure android_id / advertising_id / bluetooth_address`. On Android 8+ those commands do nothing useful: the Android ID is per-app (SSAID), the Advertising ID lives inside Play Services, and the Bluetooth MAC comes from the hardware. They were replaced by real steps.

### Backup and restore

Before cleaning, AAClean saves the following to `./aaclean-backups/<serial>_<date>/`:

- `gsf-databases.tar`: the GSF database (your GSF ID)
- `settings_ssaid.xml`: every app's Android ID
- `aaclean-backup.txt`: device, Android version, date and GSF ID

`--restore DIR` puts both back and reboots. **Other Play Services and Play Store data cannot be restored.**

## ⚠️ Before you run it

- Your Google account stays on the device, but you **may need to sign in again**.
- **Google Wallet** cards, **Find My Device** and Play Store settings may be reset.
- Apps that use the Android ID (banks, some messengers) may ask you to log in again. With `--ssaid`, they will. Back up chats that are not in the cloud first (WhatsApp, Signal, Telegram secret chats...).
- **New GSF ID on custom ROMs:** Play Protect may show *"device is not certified"*. Register the new ID (shown by `--doctor`) at <https://www.google.com/android/uncertified>.
- The device reboots at the end (unless `--no-reboot`).

## 🔧 Troubleshooting

| Message | Solution |
|---|---|
| `adb not found` | Install ADB (see Requirements) |
| `No Android device found` | Cable, USB debugging on, accept the prompt on the device, check `adb devices` |
| `not authorized` | Unlock the phone and accept *Allow USB debugging* |
| `Several devices are connected` | Use `--serial SERIAL` (see `adb devices`) |
| `Root access not available` | In Magisk/KernelSU grant root to **Shell** and accept the prompt, or use `--no-root` |
| `✗ ... protected package` | The app is a device admin (e.g. Find My Device): disable it in *Settings › Security › Device admin apps* |
| GSF ID "not generated yet" | Google check-in takes a few minutes with internet. Run `--doctor` later |
| `install sqlite3` | Only needed to display the GSF ID |

To report a bug, open an issue and attach the output of `./aclean.sh --doctor`.

## ✅ Tested on

| Android | Status |
|---|---|
| 14 (SDK 34) | ✅ |
| 15 (SDK 35) | ✅ |
| 16 (SDK 36) | ✅ |

The automated tests (`tests/`) run on Linux and macOS with a fake `adb`, including bash 3.2.

## 🧑‍💻 Development

```bash
bats tests/              # run the tests (https://github.com/bats-core/bats-core)
shellcheck aclean.sh     # lint
```

`tests/fake-adb` simulates a device. Its behaviour is controlled with environment variables (no root, missing packages, failing `pm clear`, ...); see the top of the file.

## 🤝 Credits

- **Author:** [@nerdcuba](https://github.com/nerdcuba)
- Idea for per-app SSAID changes: [DeviceIDChanger by sidex15](https://github.com/sidex15/deviceidchanger)

## 📜 License

[MIT](LICENSE). Use at your own risk: this tool changes system data on rooted devices.
