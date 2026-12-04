#!/usr/bin/env bash
#
# AAClean — Google Services Framework (GSF) cleaner for rooted Android 14/15/16
# https://github.com/nerdcuba/AAClean
#
# Copyright (c) 2025-2026 nerdcuba — MIT License (see LICENSE)
#
# Compatible with bash 3.2+ (macOS default bash) and Linux.

set -uo pipefail

VERSION="2.1.0"
BRAND_AUTHOR="@nerdcuba"
BRAND_URL="github.com/nerdcuba/AAClean"
BRAND_TAGLINE="Google Services cleaner for Android 14 · 15 · 16"
ADB="${AACLEAN_ADB:-adb}"

# Paths on the device
GSF_DATA=/data/data/com.google.android.gsf
SSAID_FILE=/data/system/users/0/settings_ssaid.xml
DEV_TMP=/data/local/tmp/aaclean

# Exit codes
EXIT_OK=0
EXIT_ERROR=1
EXIT_USAGE=2
EXIT_STEP_FAILED=3

# Cleaning steps: id -> package / label
ALL_STEPS="gsf gms vending"

step_pkg() {
	case "$1" in
	gsf) echo com.google.android.gsf ;;
	gms) echo com.google.android.gms ;;
	vending) echo com.android.vending ;;
	*) return 1 ;;
	esac
}

step_label() {
	case "$1" in
	gsf) echo "Google Services Framework (GSF ID)" ;;
	gms) echo "Google Play Services (incl. Advertising ID)" ;;
	vending) echo "Google Play Store" ;;
	*) return 1 ;;
	esac
}

profile_steps() {
	case "$1" in
	full) echo "gsf gms vending" ;;
	notifications) echo "gsf gms" ;;
	store) echo "vending" ;;
	*) return 1 ;;
	esac
}

# ---------------------------------------------------------------------------
# Options
# ---------------------------------------------------------------------------

reset_options() {
	OPT_YES=0
	OPT_DRY=0
	SERIAL="${ANDROID_SERIAL:-}"
	OPT_REBOOT=1
	OPT_ONLY=""
	OPT_SKIP=""
	OPT_PROFILE="full"
	OPT_VERBOSE=0
	OPT_LOG=""
	OPT_NOROOT=0
	OPT_BACKUP_DIR=""
	OPT_NO_BACKUP=0
	OPT_BACKUP_ONLY=0
	OPT_RESTORE=""
	OPT_WAIT=0
	OPT_DOCTOR=0
	OPT_SSAID=""
	OPT_COLOR="auto"
	WAIT_TIMEOUT="${AACLEAN_WAIT_TIMEOUT:-180}"
}

usage() {
	cat <<EOF
AAClean v$VERSION by $BRAND_AUTHOR — $BRAND_TAGLINE
https://$BRAND_URL

Usage: $(basename "$0") [options]

Modes (default: clean):
      --doctor              Show device diagnostics and exit (changes nothing)
      --backup-only         Back up GSF ID + SSAIDs and exit (see --backup)
      --restore DIR         Restore a backup made by AAClean, then reboot

What to clean:
  -p, --profile NAME        full (default) = gsf,gms,vending
                            notifications  = gsf,gms
                            store          = vending
      --only LIST           Comma list of steps: gsf,gms,vending
      --skip LIST           Comma list of steps to leave out
      --ssaid PKG|all       Also reset the Android ID (SSAID) of one app,
                            or of every app ("all"). Requires root.

Device and safety:
  -s, --serial SERIAL       Device to use when several are connected
                            (also read from \$ANDROID_SERIAL)
      --no-root             Run without root: only "pm clear" steps, no
                            backup, no SSAID, no GSF ID read
  -b, --backup DIR          Backup directory (default: ./aaclean-backups/...)
      --no-backup           Do not back up before cleaning
  -n, --dry-run             Show what would be done, change nothing
  -y, --yes                 Do not ask for confirmation
      --no-reboot           Do not reboot at the end
  -w, --wait                After reboot, wait for boot and show the new GSF ID

Output:
  -v, --verbose             Show every adb command
      --log FILE            Also append all output to FILE
      --no-color            Disable colors and emojis (also: NO_COLOR=1)
  -h, --help                Show this help
  -V, --version             Show version

Exit codes: 0 ok, 1 error, 2 bad usage, 3 one or more steps failed.

Examples:
  $(basename "$0")                         # interactive full clean
  $(basename "$0") --doctor                # diagnostics only
  $(basename "$0") -p notifications -y -w  # fix push notifications, no prompts
  $(basename "$0") --ssaid com.example.app # new Android ID for one app
  $(basename "$0") --restore ./aaclean-backups/ABC123_20261204-101500
EOF
}

# Requires a value for option $1; $2 is the value (may be empty/missing).
need_value() {
	if [ -z "${2:-}" ] || [ "${2#-}" != "$2" ]; then
		echo "Option $1 requires a value" >&2
		return 1
	fi
}

# Validates a comma separated list of step ids.
validate_steps() {
	local list=$1 s
	for s in $(echo "$list" | tr ',' ' '); do
		if ! step_pkg "$s" >/dev/null; then
			echo "Unknown step '$s' (valid: gsf, gms, vending)" >&2
			return 1
		fi
	done
}

valid_package_name() {
	case "$1" in
	'' | *[!A-Za-z0-9._]* | .* | *.) return 1 ;;
	*.*) return 0 ;;
	*) return 1 ;;
	esac
}

# Parses arguments into OPT_* globals. Returns non-zero on bad usage.
parse_args() {
	local opt val
	while [ $# -gt 0 ]; do
		opt=$1
		val=""
		case "$opt" in
		--*=*)
			val=${opt#*=}
			opt=${opt%%=*}
			set -- "$opt" "$val" "${@:2}"
			;;
		esac
		case "$opt" in
		-h | --help) OPT_HELP=1 ;;
		-V | --version) OPT_VERSION=1 ;;
		-y | --yes) OPT_YES=1 ;;
		-n | --dry-run) OPT_DRY=1 ;;
		-v | --verbose) OPT_VERBOSE=1 ;;
		-w | --wait) OPT_WAIT=1 ;;
		--no-reboot) OPT_REBOOT=0 ;;
		--no-root) OPT_NOROOT=1 ;;
		--no-backup) OPT_NO_BACKUP=1 ;;
		--no-color) OPT_COLOR="never" ;;
		--doctor) OPT_DOCTOR=1 ;;
		--backup-only) OPT_BACKUP_ONLY=1 ;;
		-s | --serial)
			need_value "$opt" "${2:-}" || return 1
			SERIAL=$2
			shift
			;;
		-p | --profile)
			need_value "$opt" "${2:-}" || return 1
			if ! profile_steps "$2" >/dev/null; then
				echo "Unknown profile '$2' (valid: full, notifications, store)" >&2
				return 1
			fi
			OPT_PROFILE=$2
			shift
			;;
		--only)
			need_value "$opt" "${2:-}" || return 1
			validate_steps "$2" || return 1
			OPT_ONLY=$2
			shift
			;;
		--skip)
			need_value "$opt" "${2:-}" || return 1
			validate_steps "$2" || return 1
			OPT_SKIP=$2
			shift
			;;
		--ssaid)
			need_value "$opt" "${2:-}" || return 1
			if [ "$2" != all ] && ! valid_package_name "$2"; then
				echo "Invalid package name for --ssaid: '$2'" >&2
				return 1
			fi
			if [ "$2" = android ]; then
				echo "--ssaid android is not allowed (it holds the key for every app; use --ssaid all)" >&2
				return 1
			fi
			OPT_SSAID=$2
			shift
			;;
		-b | --backup)
			need_value "$opt" "${2:-}" || return 1
			OPT_BACKUP_DIR=$2
			shift
			;;
		--restore)
			need_value "$opt" "${2:-}" || return 1
			OPT_RESTORE=$2
			shift
			;;
		--log)
			need_value "$opt" "${2:-}" || return 1
			OPT_LOG=$2
			shift
			;;
		*)
			echo "Unknown option: $opt (see --help)" >&2
			return 1
			;;
		esac
		shift
	done

	local modes=$((OPT_DOCTOR + OPT_BACKUP_ONLY))
	[ -n "$OPT_RESTORE" ] && modes=$((modes + 1))
	if [ "$modes" -gt 1 ]; then
		echo "--doctor, --backup-only and --restore cannot be combined" >&2
		return 1
	fi
	if [ "$OPT_NOROOT" = 1 ]; then
		if [ -n "$OPT_SSAID" ] || [ "$OPT_BACKUP_ONLY" = 1 ] || [ -n "$OPT_RESTORE" ]; then
			echo "--ssaid, --backup-only and --restore need root (remove --no-root)" >&2
			return 1
		fi
	fi
	return 0
}

# Final list of step ids (space separated) from profile/--only/--skip.
selected_steps() {
	local base s out=""
	if [ -n "$OPT_ONLY" ]; then
		base=$(echo "$OPT_ONLY" | tr ',' ' ')
	else
		base=$(profile_steps "$OPT_PROFILE")
	fi
	# Keep canonical order, drop skipped and duplicates.
	for s in $ALL_STEPS; do
		case " $base " in *" $s "*) ;; *) continue ;; esac
		case ",$OPT_SKIP," in *",$s,"*) continue ;; esac
		out="$out $s"
	done
	echo "${out# }"
}

# ---------------------------------------------------------------------------
# UI
# ---------------------------------------------------------------------------

setup_ui() {
	local fancy=1
	if [ "$OPT_COLOR" = never ] || [ -n "${NO_COLOR:-}" ] || [ ! -t 1 ] || [ -n "$OPT_LOG" ]; then
		fancy=0
	fi
	if [ "$fancy" = 1 ]; then
		C_RED=$'\033[31m' C_GREEN=$'\033[32m' C_YELLOW=$'\033[33m'
		C_CYAN=$'\033[36m' C_MAGENTA=$'\033[35m'
		C_BOLD=$'\033[1m' C_DIM=$'\033[2m' C_RESET=$'\033[0m'
		I_OK="✓" I_FAIL="✗" I_SKIP="⏭" I_WARN="⚠️ " I_INFO="•"
	else
		C_RED="" C_GREEN="" C_YELLOW="" C_BOLD="" C_DIM="" C_RESET=""
		C_CYAN="" C_MAGENTA=""
		I_OK="[OK]" I_FAIL="[FAIL]" I_SKIP="[SKIP]" I_WARN="[WARN]" I_INFO="-"
	fi
	FANCY=$fancy
}

say() { printf '%s\n' "$*"; }
# title [ICON] TEXT — section header; the icon is only shown on a terminal.
title() {
	local icon=""
	if [ $# -gt 1 ]; then
		icon=$1
		shift
	fi
	if [ "${FANCY:-0}" = 1 ] && [ -n "$icon" ]; then
		printf '\n%s%s %s%s\n' "$C_BOLD$C_CYAN" "$icon" "$*" "$C_RESET"
	else
		printf '\n%s%s%s\n' "$C_BOLD$C_CYAN" "$*" "$C_RESET"
	fi
}
warn() { printf '%s%s %s%s\n' "$C_YELLOW" "$I_WARN" "$*" "$C_RESET" >&2; }
err() { printf '%s%s %s%s\n' "$C_RED" "$I_FAIL" "$*" "$C_RESET" >&2; }
die() {
	err "$1"
	exit "${2:-$EXIT_ERROR}"
}
debug() {
	if [ "$OPT_VERBOSE" = 1 ]; then printf '%s    $ %s%s\n' "$C_DIM" "$*" "$C_RESET" >&2; fi
	return 0
}
kv() { printf '  %-18s %s\n' "$1" "$2"; }

STEPS_OK=0
STEPS_FAIL=0
STEPS_SKIP=0
CHANGED=0

mark_ok() {
	STEPS_OK=$((STEPS_OK + 1))
	printf '  %s%s%s %s\n' "$C_GREEN" "$I_OK" "$C_RESET" "$*"
}
# Like mark_ok, but not counted in the summary.
note_ok() {
	printf '  %s%s%s %s\n' "$C_GREEN" "$I_OK" "$C_RESET" "$*"
}
mark_fail() {
	STEPS_FAIL=$((STEPS_FAIL + 1))
	printf '  %s%s%s %s\n' "$C_RED" "$I_FAIL" "$C_RESET" "$*"
}
mark_skip() {
	STEPS_SKIP=$((STEPS_SKIP + 1))
	printf '  %s%s%s %s\n' "$C_YELLOW" "$I_SKIP" "$C_RESET" "$*"
}

interactive() { [ -t 0 ] && [ "$OPT_YES" = 0 ]; }

# Asks the user to type YES. Skipped with --yes or --dry-run.
confirm() {
	local prompt=$1 answer
	if [ "$OPT_YES" = 1 ] || [ "$OPT_DRY" = 1 ]; then return 0; fi
	if [ ! -t 0 ]; then
		die "Not running in a terminal: pass --yes to confirm" "$EXIT_USAGE"
	fi
	printf '\n%s%s%s ' "$C_BOLD" "$prompt" "$C_RESET"
	read -r answer || answer=""
	[ "$answer" = YES ] || [ "$answer" = yes ]
}

countdown() {
	local n=$1 msg=$2
	if [ "$FANCY" = 1 ] && [ "$OPT_YES" = 0 ]; then
		while [ "$n" -gt 0 ]; do
			printf '\r  %s %s... ' "$msg" "$n"
			sleep 1
			n=$((n - 1))
		done
		printf '\r\033[K'
	fi
}

# ---------------------------------------------------------------------------
# adb helpers
# ---------------------------------------------------------------------------

adb_run() {
	debug "adb ${SERIAL:+-s $SERIAL }$*"
	if [ -n "$SERIAL" ]; then
		"$ADB" -s "$SERIAL" "$@" </dev/null
	else
		"$ADB" "$@" </dev/null
	fi
}

# Runs a command string with the device's shell user.
dev_sh() {
	adb_run shell "$1" | tr -d '\r'
}

# Runs a command string as root. The command must not contain single quotes.
dev_su() {
	adb_run shell "su -c '$1'" | tr -d '\r'
}

# Runs as root when available (and allowed), otherwise as shell.
dev_priv() {
	if [ "${USE_ROOT:-0}" = 1 ]; then dev_su "$1"; else dev_sh "$1"; fi
}

dev_prop() {
	dev_sh "getprop $1" 2>/dev/null
}

# Prints serials of connected devices in the given state (default: device).
list_devices() {
	"$ADB" devices 2>/dev/null | tr -d '\r' | awk -v st="${1:-device}" 'NR > 1 && $2 == st { print $1 }'
}

count_lines() {
	if [ -z "$1" ]; then echo 0; else printf '%s\n' "$1" | wc -l | tr -d ' '; fi
}

select_device() {
	local devs n state
	if [ -n "$SERIAL" ]; then
		state=$("$ADB" -s "$SERIAL" get-state 2>/dev/null | tr -d '\r')
		[ "$state" = device ] || die "Device '$SERIAL' not found or not authorized (state: ${state:-none})"
		return 0
	fi
	devs=$(list_devices device)
	n=$(count_lines "$devs")
	if [ "$n" = 0 ]; then
		if [ -n "$(list_devices unauthorized)" ]; then
			die "Device found but not authorized: unlock it and accept the 'Allow USB debugging' prompt"
		fi
		err "No Android device found"
		say "  1. Connect the device via USB (or 'adb connect IP:PORT')"
		say "  2. Enable USB debugging in Developer options"
		say "  3. Accept the authorization prompt on the device"
		exit "$EXIT_ERROR"
	fi
	if [ "$n" = 1 ]; then
		SERIAL=$devs
		return 0
	fi
	if interactive; then
		say "Several devices are connected:"
		printf '%s\n' "$devs" | awk '{ printf "  %d) %s\n", NR, $0 }'
		local choice
		printf 'Choose a device [1-%s]: ' "$n"
		read -r choice || choice=""
		case "$choice" in
		'' | *[!0-9]*) die "Invalid choice" "$EXIT_USAGE" ;;
		esac
		if [ "$choice" -lt 1 ] || [ "$choice" -gt "$n" ]; then die "Invalid choice" "$EXIT_USAGE"; fi
		SERIAL=$(printf '%s\n' "$devs" | sed -n "${choice}p")
	else
		err "Several devices are connected; choose one with --serial:"
		printf '%s\n' "$devs" | sed 's/^/  /' >&2
		exit "$EXIT_USAGE"
	fi
}

HAS_ROOT=0
USE_ROOT=0
ROOT_INFO=""

detect_root() {
	local out
	out=$(dev_sh "su -c id" 2>&1)
	case "$out" in
	*uid=0*)
		HAS_ROOT=1
		ROOT_INFO=$(dev_sh "su -v" 2>/dev/null | head -n 1)
		;;
	*) HAS_ROOT=0 ;;
	esac
}

pkg_installed() {
	dev_sh "pm path $1" 2>/dev/null | grep -q '^package:'
}

pkg_version() {
	dev_sh "dumpsys package $1" 2>/dev/null | awk -F= '/versionName=/ { print $2; exit }'
}

# Random lowercase hex string of $1 bytes.
rand_hex() {
	od -An -N"$1" -tx1 /dev/urandom | tr -d ' \n'
}

LOCAL_TMP=""
DEV_TMP_USED=0

local_tmp() {
	if [ -z "$LOCAL_TMP" ]; then
		LOCAL_TMP=$(mktemp -d 2>/dev/null || mktemp -d -t aaclean)
	fi
	echo "$LOCAL_TMP"
}

cleanup() {
	if [ -n "$LOCAL_TMP" ] && [ -d "$LOCAL_TMP" ]; then rm -rf "$LOCAL_TMP"; fi
	if [ "$DEV_TMP_USED" = 1 ] && [ "$HAS_ROOT" = 1 ]; then
		dev_su "rm -rf $DEV_TMP" >/dev/null 2>&1 || true
	fi
}

# Recreates the device temp dir (as root) and makes it readable by adb pull.
dev_tmp_reset() {
	DEV_TMP_USED=1
	dev_su "rm -rf $DEV_TMP; mkdir -p $DEV_TMP; chmod 777 $DEV_TMP" >/dev/null 2>&1
}

# ---------------------------------------------------------------------------
# GSF ID
# ---------------------------------------------------------------------------

# Prints the GSF ID (decimal) or nothing. Requires root and sqlite3 on the PC.
read_gsf_id() {
	local tmp db id=""
	[ "$HAS_ROOT" = 1 ] || return 1
	tmp="$(local_tmp)/gsf.$$.$RANDOM"
	mkdir -p "$tmp"
	dev_tmp_reset
	dev_su "mkdir -p $DEV_TMP/gs; cp $GSF_DATA/databases/gservices.db* $DEV_TMP/gs/; chmod -R 755 $DEV_TMP" >/dev/null 2>&1
	adb_run pull "$DEV_TMP/gs" "$tmp" >/dev/null 2>&1
	db=$(find "$tmp" -name gservices.db 2>/dev/null | head -n 1)
	if [ -n "$db" ] && command -v sqlite3 >/dev/null 2>&1; then
		id=$(sqlite3 "$db" "select value from main where name='android_id';" 2>/dev/null | head -n 1)
	fi
	rm -rf "$tmp"
	case "$id" in
	'' | *[!0-9-]*) return 1 ;;
	esac
	echo "$id"
}

format_gsf_id() {
	if [ -z "$1" ]; then
		echo "unknown"
	else
		printf '%s (hex %x)' "$1" "$1"
	fi
}

gsf_id_hint() {
	if [ "$HAS_ROOT" != 1 ]; then
		echo "unknown (needs root)"
	elif ! command -v sqlite3 >/dev/null 2>&1; then
		echo "unknown (install sqlite3 on this computer)"
	else
		echo "not generated yet"
	fi
}

# ---------------------------------------------------------------------------
# SSAID (per-app Android ID)
# ---------------------------------------------------------------------------

# Edits a settings_ssaid.xml (text form) read from stdin.
#   $1 = package name -> that app's SSAID is replaced by $2 (16 hex chars)
#   $1 = all          -> every entry and the userkey are removed, so Android
#                        generates a new key and new IDs for every app
# Prints the edited XML on stdout and the number of changed entries on fd 3.
ssaid_edit() {
	local target=$1 newval=${2:-}
	awk -v target="$target" -v newval="$newval" '
		{ buf = buf $0 "\n" }
		END {
			gsub(/\/>/, "/>\n", buf)
			n = split(buf, lines, "\n")
			changed = 0
			for (i = 1; i <= n; i++) {
				l = lines[i]
				if (l ~ /^[ \t\r]*$/) continue
				p = index(l, "<setting ")
				if (p > 0) {
					if (target == "all") {
						pre = substr(l, 1, p - 1)
						if (pre ~ /[^ \t\r]/) print pre
						changed++
						continue
					}
					if (index(l, "package=\"" target "\"") > 0) {
						gsub(/ value="[^"]*"/, " value=\"" newval "\"", l)
						gsub(/ defaultValue="[^"]*"/, " defaultValue=\"" newval "\"", l)
						changed++
					}
				}
				print l
			}
			print changed > "/dev/fd/3"
		}'
}

ssaid_is_abx() {
	[ "$(dev_su "head -c 3 $SSAID_FILE" 2>/dev/null)" = ABX ]
}

# Pulls settings_ssaid.xml (converted to text XML) to $1. Prints "abx" or "xml".
ssaid_pull() {
	local dest=$1 fmt=xml
	if ssaid_is_abx; then fmt=abx; fi
	dev_tmp_reset
	if [ "$fmt" = abx ]; then
		dev_su "abx2xml $SSAID_FILE $DEV_TMP/ssaid.xml; chmod 644 $DEV_TMP/ssaid.xml" >/dev/null 2>&1
	else
		dev_su "cp $SSAID_FILE $DEV_TMP/ssaid.xml; chmod 644 $DEV_TMP/ssaid.xml" >/dev/null 2>&1
	fi
	adb_run pull "$DEV_TMP/ssaid.xml" "$dest" >/dev/null 2>&1 || return 1
	grep -q '<settings' "$dest" 2>/dev/null || return 1
	echo "$fmt"
}

# Writes text XML $1 back to settings_ssaid.xml in format $2 (abx|xml).
ssaid_push() {
	local src=$1 fmt=$2 conv
	adb_run push "$src" "$DEV_TMP/ssaid.new.xml" >/dev/null 2>&1 || return 1
	if [ "$fmt" = abx ]; then
		conv="xml2abx $DEV_TMP/ssaid.new.xml $SSAID_FILE.aaclean"
	else
		conv="cp $DEV_TMP/ssaid.new.xml $SSAID_FILE.aaclean"
	fi
	dev_su "$conv && chown 1000:1000 $SSAID_FILE.aaclean && chmod 600 $SSAID_FILE.aaclean && mv $SSAID_FILE.aaclean $SSAID_FILE && (restorecon $SSAID_FILE 2>/dev/null; true) && echo AACLEAN_OK" 2>/dev/null | grep -q AACLEAN_OK
}

ssaid_entries() {
	grep -o '<setting [^>]*package="[^"]*"' "$1" 2>/dev/null | grep -vc 'name="userkey"' || true
}

run_ssaid_step() {
	local target=$1 tmp fmt label newval count
	if [ "$target" = all ]; then label="Android ID (SSAID) of all apps"; else label="Android ID (SSAID) of $target"; fi
	if [ "$HAS_ROOT" != 1 ]; then
		mark_skip "$label — needs root"
		return
	fi
	tmp="$(local_tmp)/ssaid"
	mkdir -p "$tmp"
	if ! fmt=$(ssaid_pull "$tmp/ssaid.xml"); then
		mark_fail "$label — could not read $SSAID_FILE"
		return
	fi
	debug "settings_ssaid.xml format: $fmt"
	if [ "$target" != all ] && ! grep -q "package=\"$target\"" "$tmp/ssaid.xml"; then
		mark_skip "$label — app has no Android ID yet (not installed or never opened)"
		return
	fi
	newval=$(rand_hex 8)
	if ! ssaid_edit "$target" "$newval" <"$tmp/ssaid.xml" >"$tmp/ssaid.new.xml" 3>"$tmp/count"; then
		mark_fail "$label — could not edit the XML"
		return
	fi
	count=$(cat "$tmp/count" 2>/dev/null || echo 0)
	if ! grep -q '<settings' "$tmp/ssaid.new.xml" || ! grep -q '</settings>' "$tmp/ssaid.new.xml"; then
		mark_fail "$label — edited XML looks invalid, nothing was written"
		return
	fi
	if [ "$OPT_DRY" = 1 ]; then
		mark_ok "$label — would change $count entr$( [ "$count" = 1 ] && echo y || echo ies) (dry-run)"
		return
	fi
	if [ "$target" != all ]; then
		dev_priv "am force-stop $target" >/dev/null 2>&1 || true
	fi
	if ssaid_push "$tmp/ssaid.new.xml" "$fmt"; then
		CHANGED=1
		if [ "$target" = all ]; then
			mark_ok "$label — $count entries removed, new IDs on next boot"
		else
			mark_ok "$label — new ID $newval (applies after reboot)"
		fi
	else
		mark_fail "$label — could not write $SSAID_FILE"
	fi
}

# ---------------------------------------------------------------------------
# Backup / restore
# ---------------------------------------------------------------------------

default_backup_dir() {
	echo "./aaclean-backups/${SERIAL//[^A-Za-z0-9._-]/_}_$(date +%Y%m%d-%H%M%S)"
}

# Backs up GSF databases and settings_ssaid.xml into $1.
do_backup() {
	local dir=$1 ok=0 gsf_id
	mkdir -p "$dir" || {
		err "Cannot create backup directory $dir"
		return 1
	}
	gsf_id=$(read_gsf_id) || gsf_id=""
	dev_tmp_reset
	dev_su "tar -cf $DEV_TMP/gsf-databases.tar -C $GSF_DATA databases; cp $SSAID_FILE $DEV_TMP/settings_ssaid.xml; chmod -R 755 $DEV_TMP" >/dev/null 2>&1
	if adb_run pull "$DEV_TMP/gsf-databases.tar" "$dir/gsf-databases.tar" >/dev/null 2>&1 && [ -s "$dir/gsf-databases.tar" ]; then
		ok=$((ok + 1))
	else
		rm -f "$dir/gsf-databases.tar"
		warn "Could not back up GSF databases"
	fi
	if adb_run pull "$DEV_TMP/settings_ssaid.xml" "$dir/settings_ssaid.xml" >/dev/null 2>&1 && [ -s "$dir/settings_ssaid.xml" ]; then
		ok=$((ok + 1))
	else
		rm -f "$dir/settings_ssaid.xml"
		warn "Could not back up $SSAID_FILE"
	fi
	{
		echo "aaclean_version=$VERSION"
		echo "date=$(date '+%Y-%m-%d %H:%M:%S')"
		echo "serial=$SERIAL"
		echo "model=$DEVICE_MODEL"
		echo "android=$DEVICE_RELEASE"
		echo "sdk=$DEVICE_SDK"
		echo "gsf_id=$gsf_id"
	} >"$dir/aaclean-backup.txt"
	[ "$ok" -gt 0 ]
}

restore_backup() {
	local dir=$1 bserial
	[ -d "$dir" ] || die "Backup directory not found: $dir"
	[ -f "$dir/aaclean-backup.txt" ] || die "Not an AAClean backup (missing aaclean-backup.txt): $dir"
	if [ ! -f "$dir/gsf-databases.tar" ] && [ ! -f "$dir/settings_ssaid.xml" ]; then
		die "Backup is empty: $dir"
	fi
	bserial=$(sed -n 's/^serial=//p' "$dir/aaclean-backup.txt")

	title "♻️ " "Restore backup"
	kv "Backup" "$dir"
	sed -n 's/^date=/Made on:/p; s/^model=/Model:/p; s/^gsf_id=\(..*\)/GSF ID:\1/p' "$dir/aaclean-backup.txt" |
		while IFS=: read -r k v; do kv "$k" "$v"; done
	if [ -n "$bserial" ] && [ "$bserial" != "$SERIAL" ]; then
		warn "This backup was made on another device ($bserial), this one is $SERIAL"
	fi
	say ""
	say "This replaces the current GSF data and per-app Android IDs with the"
	say "backed up ones and reboots the device. Other Google data is not restored."
	confirm "Type YES to restore:" || die "Cancelled"

	if [ "$OPT_DRY" = 1 ]; then
		say "  (dry-run) would push and restore the files above, then reboot"
		return 0
	fi

	dev_tmp_reset
	if [ -f "$dir/gsf-databases.tar" ]; then
		if adb_run push "$dir/gsf-databases.tar" "$DEV_TMP/gsf-databases.tar" >/dev/null 2>&1 &&
			dev_su "am force-stop com.google.android.gms; am force-stop com.google.android.gsf; uid=\$(stat -c %u $GSF_DATA) && rm -rf $GSF_DATA/databases && tar -xf $DEV_TMP/gsf-databases.tar -C $GSF_DATA && chown -R \$uid:\$uid $GSF_DATA/databases && (restorecon -R $GSF_DATA/databases 2>/dev/null; true) && echo AACLEAN_OK" 2>/dev/null | grep -q AACLEAN_OK; then
			mark_ok "GSF databases restored"
			CHANGED=1
		else
			mark_fail "GSF databases could not be restored"
		fi
	fi
	if [ -f "$dir/settings_ssaid.xml" ]; then
		if adb_run push "$dir/settings_ssaid.xml" "$DEV_TMP/settings_ssaid.xml" >/dev/null 2>&1 &&
			dev_su "cp $DEV_TMP/settings_ssaid.xml $SSAID_FILE.aaclean && chown 1000:1000 $SSAID_FILE.aaclean && chmod 600 $SSAID_FILE.aaclean && mv $SSAID_FILE.aaclean $SSAID_FILE && (restorecon $SSAID_FILE 2>/dev/null; true) && echo AACLEAN_OK" 2>/dev/null | grep -q AACLEAN_OK; then
			mark_ok "Per-app Android IDs (SSAID) restored"
			CHANGED=1
		else
			mark_fail "Per-app Android IDs (SSAID) could not be restored"
		fi
	fi
}

# ---------------------------------------------------------------------------
# Device info / doctor
# ---------------------------------------------------------------------------

DEVICE_MODEL=""
DEVICE_RELEASE=""
DEVICE_SDK=""

load_device_info() {
	DEVICE_MODEL="$(dev_prop ro.product.manufacturer) $(dev_prop ro.product.model)"
	DEVICE_RELEASE=$(dev_prop ro.build.version.release)
	DEVICE_SDK=$(dev_prop ro.build.version.sdk)
}

check_android_version() {
	case "$DEVICE_SDK" in
	'' | *[!0-9]*)
		warn "Could not read the Android version"
		return
		;;
	esac
	if [ "$DEVICE_SDK" -lt 34 ]; then
		warn "Android $DEVICE_RELEASE (SDK $DEVICE_SDK) is older than Android 14 — not tested"
	elif [ "$DEVICE_SDK" -gt 36 ]; then
		warn "Android $DEVICE_RELEASE (SDK $DEVICE_SDK) is newer than Android 16 — not tested"
	fi
}

print_device() {
	kv "Device" "$DEVICE_MODEL ($SERIAL)"
	kv "Android" "$DEVICE_RELEASE (SDK $DEVICE_SDK)"
	if [ "$HAS_ROOT" = 1 ]; then
		kv "Root" "yes${ROOT_INFO:+ ($ROOT_INFO)}"
	else
		kv "Root" "no"
	fi
}

run_doctor() {
	local s pkg v gsf fmt tmp
	title "🩺" "AAClean doctor"
	print_device
	kv "Build" "$(dev_prop ro.build.fingerprint)"
	kv "Security patch" "$(dev_prop ro.build.version.security_patch)"
	kv "SELinux" "$(dev_sh getenforce 2>/dev/null)"
	title "📦" "Google apps"
	for s in $ALL_STEPS; do
		pkg=$(step_pkg "$s")
		if pkg_installed "$pkg"; then
			v=$(pkg_version "$pkg")
			kv "$s" "$pkg ${v:-?}"
		else
			kv "$s" "$pkg (not installed)"
		fi
	done
	title "🆔" "Identifiers"
	if gsf=$(read_gsf_id); then
		kv "GSF ID" "$(format_gsf_id "$gsf")"
	else
		kv "GSF ID" "$(gsf_id_hint)"
	fi
	if [ "$HAS_ROOT" = 1 ]; then
		tmp="$(local_tmp)/doctor"
		mkdir -p "$tmp"
		if fmt=$(ssaid_pull "$tmp/ssaid.xml"); then
			kv "SSAID file" "$fmt, $(ssaid_entries "$tmp/ssaid.xml") app entries"
		else
			kv "SSAID file" "could not read $SSAID_FILE"
		fi
	else
		kv "SSAID file" "unknown (needs root)"
	fi
	title "💻" "This computer"
	kv "adb" "$("$ADB" version 2>/dev/null | head -n 1)"
	if command -v sqlite3 >/dev/null 2>&1; then kv "sqlite3" "yes"; else kv "sqlite3" "no (needed to read the GSF ID)"; fi
	say ""
	say "Play Protect certification: Play Store > Settings > About."
}

# ---------------------------------------------------------------------------
# Reboot / wait
# ---------------------------------------------------------------------------

reboot_device() {
	if [ "$OPT_REBOOT" = 0 ]; then
		warn "Reboot skipped (--no-reboot). Reboot the device yourself to apply the changes."
		return 0
	fi
	if [ "$OPT_DRY" = 1 ]; then
		say "  (dry-run) would reboot the device"
		return 0
	fi
	say ""
	countdown 5 "Rebooting in"
	say "Rebooting device..."
	adb_run reboot >/dev/null 2>&1 || warn "adb reboot failed — reboot the device manually"
	REBOOTED=1
}

wait_for_boot() {
	local waited=0 booted
	say "Waiting for the device to boot (up to ${WAIT_TIMEOUT}s)..."
	adb_run wait-for-device >/dev/null 2>&1
	while [ "$waited" -lt "$WAIT_TIMEOUT" ]; do
		booted=$(dev_prop sys.boot_completed)
		[ "$booted" = 1 ] && return 0
		sleep 3
		waited=$((waited + 3))
	done
	return 1
}

# ---------------------------------------------------------------------------
# Clean
# ---------------------------------------------------------------------------

run_clear_step() {
	local id=$1 pkg label out
	pkg=$(step_pkg "$id")
	label=$(step_label "$id")
	if ! pkg_installed "$pkg"; then
		mark_skip "$label — $pkg is not installed"
		return
	fi
	if [ "$OPT_DRY" = 1 ]; then
		mark_ok "$label — would run: pm clear $pkg (dry-run)"
		return
	fi
	out=$(dev_priv "pm clear $pkg" 2>&1)
	case "$out" in
	*Success*)
		CHANGED=1
		mark_ok "$label"
		[ "$id" = gsf ] && GSF_CLEARED=1
		;;
	*)
		mark_fail "$label — $(printf '%s' "${out:-no output}" | head -n 1)"
		;;
	esac
}

run_clean() {
	local steps s backup_dir gsf_before="" gsf_after=""
	steps=$(selected_steps)
	if [ -z "$steps" ] && [ -z "$OPT_SSAID" ]; then
		die "Nothing to do: every step was skipped" "$EXIT_USAGE"
	fi

	backup_dir=""
	if [ "$USE_ROOT" = 1 ] && [ "$OPT_NO_BACKUP" = 0 ]; then
		backup_dir=${OPT_BACKUP_DIR:-$(default_backup_dir)}
	fi

	title "📋" "Plan"
	for s in $steps; do say "  $I_INFO Clear $(step_label "$s")"; done
	if [ -n "$OPT_SSAID" ]; then
		if [ "$OPT_SSAID" = all ]; then say "  $I_INFO New Android ID (SSAID) for every app"; else say "  $I_INFO New Android ID (SSAID) for $OPT_SSAID"; fi
	fi
	if [ -n "$backup_dir" ]; then say "  $I_INFO Back up first to $backup_dir"; fi
	if [ "$OPT_REBOOT" = 1 ]; then say "  $I_INFO Reboot the device"; fi

	title "⚠️ " "What you should know"
	say "  $I_INFO Your Google account stays on the device, but you may need to sign in again."
	say "  $I_INFO Google Wallet cards, Find My Device and Play Store settings may be reset."
	say "  $I_INFO Apps that rely on the Android ID may ask you to log in again."
	case " $steps " in *" gsf "*)
		say "  $I_INFO New GSF ID: on custom ROMs Play Protect may show 'device is not certified'."
		say "    Fix: register the new ID at https://www.google.com/android/uncertified"
		;;
	esac
	if [ -z "$backup_dir" ]; then
		say "  $I_INFO No backup will be made: the change cannot be undone."
	fi

	confirm "Type YES to continue:" || die "Cancelled"
	[ "$OPT_DRY" = 1 ] && say "" && say "${C_YELLOW}Dry-run: nothing will be changed.${C_RESET}"

	case " $steps " in *" gsf "*)
		if [ "$HAS_ROOT" = 1 ]; then gsf_before=$(read_gsf_id) || gsf_before=""; fi
		;;
	esac

	if [ -n "$backup_dir" ]; then
		title "💾" "Backup"
		if [ "$OPT_DRY" = 1 ]; then
			note_ok "Would back up GSF data and Android IDs to $backup_dir (dry-run)"
		elif do_backup "$backup_dir"; then
			note_ok "Saved to $backup_dir"
		else
			err "Backup failed"
			if [ "$OPT_YES" = 1 ]; then
				die "Stopping because the backup failed (use --no-backup to clean without one)"
			fi
			if ! confirm "Continue WITHOUT a backup? Type YES:"; then die "Cancelled"; fi
		fi
	fi

	title "🧹" "Cleaning"
	for s in $steps; do run_clear_step "$s"; done
	if [ -n "$OPT_SSAID" ]; then run_ssaid_step "$OPT_SSAID"; fi

	title "📊" "Summary"
	say "  $STEPS_OK ok, $STEPS_FAIL failed, $STEPS_SKIP skipped"
	if [ -n "$gsf_before" ]; then kv "GSF ID before" "$(format_gsf_id "$gsf_before")"; fi
	if [ -n "$backup_dir" ] && [ "$OPT_DRY" = 0 ] && [ -d "$backup_dir" ]; then
		say "  Undo with: $(basename "$0") --restore $backup_dir"
	fi

	if [ "$CHANGED" = 1 ] || [ "$OPT_DRY" = 1 ]; then
		reboot_device
	fi

	if [ "${REBOOTED:-0}" = 1 ] && [ "$OPT_WAIT" = 1 ]; then
		if wait_for_boot; then
			mark_ok "Device booted"
			if [ "${GSF_CLEARED:-0}" = 1 ]; then
				gsf_after=$(read_gsf_id) || gsf_after=""
				if [ -n "$gsf_after" ] && [ "$gsf_after" != "$gsf_before" ]; then
					kv "GSF ID after" "$(format_gsf_id "$gsf_after")"
				else
					kv "GSF ID after" "$(gsf_id_hint) — Google check-in can take a few minutes; run --doctor later"
				fi
			fi
		else
			warn "The device did not finish booting within ${WAIT_TIMEOUT}s"
		fi
	elif [ "${REBOOTED:-0}" = 1 ]; then
		say "Reconnect the device after it boots. Check the new IDs with: $(basename "$0") --doctor"
	fi
}

# ---------------------------------------------------------------------------
# Main
# ---------------------------------------------------------------------------

banner() {
	if [ "$FANCY" = 1 ]; then
		printf '%s' "$C_BOLD$C_CYAN"
		cat <<'LOGO'
    _        _      ____ _
   / \      / \    / ___| | ___  __ _ _ __
  / _ \    / _ \  | |   | |/ _ \/ _` | '_ \
 / ___ \  / ___ \ | |___| |  __/ (_| | | | |
/_/   \_\/_/   \_\ \____|_|\___|\__,_|_| |_|
LOGO
		printf '%s' "$C_RESET"
		printf '  %s%s%s\n' "$C_BOLD" "$BRAND_TAGLINE" "$C_RESET"
		printf '  %sv%s · by %s%s%s · %s%s\n' "$C_DIM" "$VERSION" "$C_RESET$C_MAGENTA" "$BRAND_AUTHOR" "$C_RESET$C_DIM" "$BRAND_URL" "$C_RESET"
	else
		say "AAClean v$VERSION by $BRAND_AUTHOR — $BRAND_TAGLINE"
	fi
}

# Closing line after a successful run.
outro() {
	if [ "$FANCY" = 1 ]; then
		printf '\n%s✨ Done. Thanks for using AAClean!%s %s⭐ %s%s\n' "$C_BOLD$C_GREEN" "$C_RESET" "$C_DIM" "$BRAND_URL" "$C_RESET"
	else
		printf '\nDone. Thanks for using AAClean! %s\n' "$BRAND_URL"
	fi
}

on_interrupt() {
	say ""
	err "Interrupted"
	exit 130
}

main() {
	reset_options
	OPT_HELP=0
	OPT_VERSION=0
	if ! parse_args "$@"; then exit "$EXIT_USAGE"; fi
	if [ "$OPT_HELP" = 1 ]; then
		usage
		exit "$EXIT_OK"
	fi
	if [ "$OPT_VERSION" = 1 ]; then
		echo "AAClean $VERSION by $BRAND_AUTHOR (https://$BRAND_URL)"
		exit "$EXIT_OK"
	fi

	if [ -n "$OPT_LOG" ]; then
		: >>"$OPT_LOG" || die "Cannot write log file $OPT_LOG" "$EXIT_USAGE"
		exec > >(tee -a "$OPT_LOG") 2>&1
	fi
	setup_ui
	trap cleanup EXIT
	trap on_interrupt INT TERM

	banner
	command -v "$ADB" >/dev/null 2>&1 ||
		die "adb not found. Install it: apt install adb | pacman -S android-tools | dnf install android-tools | brew install android-platform-tools"

	select_device
	load_device_info

	if [ "$OPT_NOROOT" = 0 ]; then
		debug "checking root (accept the root prompt on the device if it appears)"
		detect_root
		if [ "$HAS_ROOT" = 1 ]; then USE_ROOT=1; fi
	fi

	title "📱" "Device"
	print_device
	check_android_version

	if [ "$OPT_DOCTOR" = 1 ]; then
		run_doctor
		exit "$EXIT_OK"
	fi

	if [ "$OPT_NOROOT" = 0 ] && [ "$HAS_ROOT" = 0 ]; then
		err "Root access not available."
		say "  $I_INFO Install Magisk/KernelSU/APatch and grant root to 'Shell', or"
		say "  $I_INFO run with --no-root for a partial clean (pm clear only)."
		exit "$EXIT_ERROR"
	fi

	if [ "$OPT_BACKUP_ONLY" = 1 ]; then
		local dir=${OPT_BACKUP_DIR:-$(default_backup_dir)}
		title "💾" "Backup"
		if [ "$OPT_DRY" = 1 ]; then
			mark_ok "Would back up to $dir (dry-run)"
		elif do_backup "$dir"; then
			mark_ok "Saved to $dir"
		else
			mark_fail "Backup failed"
		fi
	elif [ -n "$OPT_RESTORE" ]; then
		restore_backup "$OPT_RESTORE"
		if [ "$CHANGED" = 1 ] || [ "$OPT_DRY" = 1 ]; then reboot_device; fi
		if [ "${REBOOTED:-0}" = 1 ] && [ "$OPT_WAIT" = 1 ]; then
			if wait_for_boot; then mark_ok "Device booted"; else warn "The device did not finish booting within ${WAIT_TIMEOUT}s"; fi
		fi
	else
		run_clean
	fi

	if [ "$STEPS_FAIL" -gt 0 ]; then exit "$EXIT_STEP_FAILED"; fi
	outro
	exit "$EXIT_OK"
}

if [ "${AACLEAN_SOURCE_ONLY:-0}" != 1 ]; then
	main "$@"
fi
