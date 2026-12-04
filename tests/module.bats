#!/usr/bin/env bats
# Tests for the Magisk / KernelSU / APatch module (on-device engine + action button).
# Android commands are replaced by stubs in tests/device-stubs, and every device
# path is placed under a fake root file system ($R).

setup() {
	ROOT_DIR="$BATS_TEST_DIRNAME/.."
	ENGINE="$ROOT_DIR/module/system/bin/aaclean"
	ACTION="$ROOT_DIR/module/action.sh"
	R="$BATS_TEST_TMPDIR/root"
	export AACLEAN_ROOTFS="$R"
	export AACLEAN_DATA_DIR="$R/data/adb/aaclean"
	export AACLEAN_TEST=1
	export STUB_LOG="$BATS_TEST_TMPDIR/stub.log"
	export PATH="$BATS_TEST_DIRNAME/device-stubs:$PATH"
	: >"$STUB_LOG"

	mkdir -p "$R/data/data/com.google.android.gsf/databases" "$R/data/system/users/0" "$R/data/adb/magisk"
	{
		echo ABX
		cat "$BATS_TEST_DIRNAME/fixtures/ssaid.xml"
	} >"$R/data/system/users/0/settings_ssaid.xml"
	if command -v sqlite3 >/dev/null 2>&1; then
		sqlite3 "$R/data/data/com.google.android.gsf/databases/gservices.db" \
			"create table main (name text primary key, value text);
			 insert into main values ('android_id', '3909015577711093839');"
	else
		echo "fake gservices" >"$R/data/data/com.google.android.gsf/databases/gservices.db"
	fi
}

engine() { sh "$ENGINE" "$@"; }

refute_log() {
	if grep -q -- "$1" "$STUB_LOG"; then
		echo "unexpected call matching: $1" >&2
		grep -- "$1" "$STUB_LOG" >&2
		return 1
	fi
}

ssaid_file() { echo "$R/data/system/users/0/settings_ssaid.xml"; }
latest_backup() { find "$AACLEAN_DATA_DIR/backups" -mindepth 1 -maxdepth 1 -type d | sort | tail -n 1; }

# --------------------------------------------------------------------------

@test "engine: help and version work without root" {
	AACLEAN_TEST=0 run engine help
	[ "$status" -eq 0 ]
	[[ "$output" == *"aaclean <command>"* ]]
	run engine version
	[[ "$output" == "AAClean 2.1.0 (on-device)" ]]
}

@test "engine: refuses to run without root" {
	[ "$(id -u)" != 0 ] || skip "running as root"
	AACLEAN_TEST=0 run engine doctor
	[ "$status" -eq 1 ]
	[[ "$output" == *"must run as root"* ]]
}

@test "engine: bad usage exits 2" {
	run engine clean --bogus
	[ "$status" -eq 2 ]
	run engine clean --only gsf,nope
	[ "$status" -eq 2 ]
	run engine frobnicate
	[ "$status" -eq 2 ]
}

@test "engine: doctor shows device, root manager and SSAID file" {
	run engine doctor
	[ "$status" -eq 0 ]
	[[ "$output" == *"Google Pixel 8"* ]]
	[[ "$output" == *"Root:        Magisk"* ]]
	[[ "$output" == *"com.google.android.gms 24.49.33"* ]]
	[[ "$output" == *"SSAID file:  abx, 2 app entries"* ]]
	refute_log 'pm clear'
}

@test "engine: doctor reads the GSF ID with sqlite3" {
	command -v sqlite3 >/dev/null || skip "sqlite3 not installed"
	run engine doctor
	[[ "$output" == *"GSF ID:      3909015577711093839 (hex 363f9cf502f0284f)"* ]]
}

@test "engine: detects KernelSU and APatch" {
	rm -rf "$R/data/adb/magisk"
	mkdir -p "$R/data/adb/ksu"
	run engine doctor
	[[ "$output" == *"Root:        KernelSU"* ]]
	rm -rf "$R/data/adb/ksu"
	mkdir -p "$R/data/adb/ap"
	run engine doctor
	[[ "$output" == *"Root:        APatch"* ]]
}

@test "engine: clean backs up, clears the three apps and asks for a reboot" {
	run engine clean
	[ "$status" -eq 0 ]
	grep -q 'pm clear com.google.android.gsf' "$STUB_LOG"
	grep -q 'pm clear com.google.android.gms' "$STUB_LOG"
	grep -q 'pm clear com.android.vending' "$STUB_LOG"
	refute_log '^svc'
	b=$(latest_backup)
	[ -s "$b/gsf-databases.tar" ]
	[ -s "$b/settings_ssaid.xml" ]
	grep -q '^serial=ABC123$' "$b/aaclean-backup.txt"
	grep -q '^source=device$' "$b/aaclean-backup.txt"
	[[ "$output" == *"3 ok, 0 failed, 0 skipped"* ]]
	[[ "$output" == *"Reboot the device"* ]]
}

@test "engine: clean --reboot reboots" {
	run engine clean --reboot --no-backup
	[ "$status" -eq 0 ]
	grep -q '^svc power reboot' "$STUB_LOG"
}

@test "engine: clean --dry-run changes nothing" {
	run engine clean --dry-run
	[ "$status" -eq 0 ]
	refute_log 'pm clear'
	[ ! -d "$AACLEAN_DATA_DIR/backups" ] || [ -z "$(ls "$AACLEAN_DATA_DIR/backups")" ]
	[[ "$output" == *"would run: pm clear com.google.android.gsf"* ]]
}

@test "engine: profile and --skip select steps" {
	run engine clean -p notifications --skip gms --no-backup
	[ "$status" -eq 0 ]
	[ "$(grep -c 'pm clear' "$STUB_LOG")" -eq 1 ]
	grep -q 'pm clear com.google.android.gsf' "$STUB_LOG"
}

@test "engine: profile and backup come from the config file" {
	mkdir -p "$AACLEAN_DATA_DIR"
	printf 'PROFILE=store\nBACKUP=0\n' >"$AACLEAN_DATA_DIR/config"
	run engine clean
	[ "$status" -eq 0 ]
	[ "$(grep -c 'pm clear' "$STUB_LOG")" -eq 1 ]
	grep -q 'pm clear com.android.vending' "$STUB_LOG"
	[ -z "$(latest_backup)" ]
}

@test "engine: invalid config values fall back to defaults" {
	mkdir -p "$AACLEAN_DATA_DIR"
	# shellcheck disable=SC2016 # the literal $(reboot) must not run
	printf 'PROFILE=$(reboot)\n' >"$AACLEAN_DATA_DIR/config"
	run engine clean --no-backup
	[ "$status" -eq 0 ]
	[ "$(grep -c 'pm clear' "$STUB_LOG")" -eq 3 ]
	refute_log '^reboot'
}

@test "engine: failing pm clear exits 3" {
	FAKE_CLEAR_FAIL=com.google.android.gms run engine clean --no-backup
	[ "$status" -eq 3 ]
	[[ "$output" == *"✗ Google Play Services"*"protected package"* ]]
}

@test "engine: missing package is skipped" {
	FAKE_PKGS="com.google.android.gsf" run engine clean --no-backup
	[ "$status" -eq 0 ]
	[[ "$output" == *"1 ok, 0 failed, 2 skipped"* ]]
}

@test "engine: ssaid PKG writes a new ID in ABX format" {
	run engine ssaid com.example.app
	[ "$status" -eq 0 ]
	grep -q '^xml2abx' "$STUB_LOG"
	grep -q '^am force-stop com.example.app' "$STUB_LOG"
	grep -q '^chown 1000:1000' "$STUB_LOG"
	f=$(ssaid_file)
	[ "$(head -n 1 "$f")" = ABX ]
	new=$(grep -o 'value="[0-9a-f]*" package="com.example.app"' "$f" | cut -d'"' -f2)
	[[ "$new" =~ ^[0-9a-f]{16}$ ]]
	[ "$new" != 1111111111111111 ]
	grep -q 'value="2222222222222222" package="com.example.app2"' "$f"
	[ -s "$(latest_backup)/settings_ssaid.xml" ]
	[[ "$output" == *"new ID $new"* ]]
}

@test "engine: ssaid all removes every entry" {
	run engine ssaid all --no-backup
	[ "$status" -eq 0 ]
	! grep -q '<setting ' "$(ssaid_file)" || false
	grep -q '</settings>' "$(ssaid_file)"
}

@test "engine: ssaid with an invalid package is rejected" {
	run engine ssaid 'com.x;reboot'
	[ "$status" -eq 2 ]
	run engine ssaid android
	[ "$status" -eq 2 ]
	refute_log 'xml2abx'
}

@test "engine: ssaid for an app without an entry is skipped" {
	run engine ssaid com.not.there --no-backup
	[ "$status" -eq 0 ]
	[[ "$output" == *"⏭ Android ID (SSAID) of com.not.there"* ]]
	refute_log 'xml2abx'
}

@test "engine: ssaid write failure exits 3 and keeps the file" {
	before=$(cat "$(ssaid_file)")
	FAKE_WRITE_FAIL=1 run engine ssaid com.example.app --no-backup
	[ "$status" -eq 3 ]
	[ "$(cat "$(ssaid_file)")" = "$before" ]
}

@test "engine: plain XML SSAID file is written without xml2abx" {
	cp "$BATS_TEST_DIRNAME/fixtures/ssaid.xml" "$(ssaid_file)"
	run engine ssaid com.example.app --no-backup
	[ "$status" -eq 0 ]
	refute_log 'xml2abx'
	grep -q '^<?xml' "$(ssaid_file)"
}

@test "engine: backup, list and restore the latest" {
	original=$(cat "$(ssaid_file)")
	run engine backup
	[ "$status" -eq 0 ]
	name=$(basename "$(latest_backup)")
	run engine backups --names
	[ "$output" = "$name" ]
	run engine ssaid all --no-backup
	[ "$(cat "$(ssaid_file)")" != "$original" ]
	rm -rf "$R/data/data/com.google.android.gsf/databases"
	run engine restore
	[ "$status" -eq 0 ]
	[ "$(cat "$(ssaid_file)")" = "$original" ]
	[ -f "$R/data/data/com.google.android.gsf/databases/gservices.db" ]
	[[ "$output" == *"GSF databases restored"* ]]
	[[ "$output" == *"(SSAID) restored"* ]]
}

@test "engine: restore rejects unsafe names and missing backups" {
	run engine restore ../../etc
	[ "$status" -eq 2 ]
	run engine restore
	[ "$status" -eq 1 ]
	[[ "$output" == *"No backups found"* ]]
}

@test "engine: restores a backup made by the PC script" {
	pc="$BATS_TEST_TMPDIR/pc-backup"
	mkdir -p "$pc"
	printf 'aaclean_version=2.0.0\nserial=ABC123\n' >"$pc/aaclean-backup.txt"
	cp "$BATS_TEST_DIRNAME/fixtures/ssaid.xml" "$pc/settings_ssaid.xml"
	run engine restore "$pc"
	[ "$status" -eq 0 ]
	cmp -s "$pc/settings_ssaid.xml" "$(ssaid_file)"
}

# --------------------------------------------------------------------------
# Action button
# --------------------------------------------------------------------------

@test "action: first tap shows info, second tap cleans" {
	run sh "$ACTION"
	[ "$status" -eq 0 ]
	[[ "$output" == *"doctor"* ]]
	[[ "$output" == *"Tap Action AGAIN"* ]]
	refute_log 'pm clear'
	run sh "$ACTION"
	[ "$status" -eq 0 ]
	grep -q 'pm clear com.google.android.gsf' "$STUB_LOG"
	[ ! -f "$AACLEAN_DATA_DIR/.armed" ]
}

@test "action: an old first tap does not count" {
	mkdir -p "$AACLEAN_DATA_DIR"
	echo $(($(date +%s) - 120)) >"$AACLEAN_DATA_DIR/.armed"
	run sh "$ACTION"
	refute_log 'pm clear'
	[[ "$output" == *"Tap Action AGAIN"* ]]
}

@test "action: ACTION_REBOOT=1 reboots after cleaning" {
	mkdir -p "$AACLEAN_DATA_DIR"
	printf 'ACTION_REBOOT=1\nBACKUP=0\n' >"$AACLEAN_DATA_DIR/config"
	date +%s >"$AACLEAN_DATA_DIR/.armed"
	run sh "$ACTION"
	[ "$status" -eq 0 ]
	grep -q '^svc power reboot' "$STUB_LOG"
}

# --------------------------------------------------------------------------
# Packaging
# --------------------------------------------------------------------------

@test "build: versions agree and the zip has the module files" {
	command -v zip >/dev/null || command -v python3 >/dev/null || skip "no zip tool"
	cp -r "$ROOT_DIR/module" "$ROOT_DIR/build-module.sh" "$BATS_TEST_TMPDIR/"
	run "$BATS_TEST_TMPDIR/build-module.sh"
	[ "$status" -eq 0 ]
	zipfile="$BATS_TEST_TMPDIR/$output"
	[ -f "$zipfile" ]
	list=$(unzip -l "$zipfile" 2>/dev/null || python3 -m zipfile -l "$zipfile")
	for f in module.prop customize.sh action.sh system/bin/aaclean webroot/index.html META-INF/com/google/android/update-binary; do
		[[ "$list" == *"$f"* ]]
	done
	[[ "$list" != *"update.json"* ]]
}

@test "build: refuses mismatched versions" {
	cp -r "$ROOT_DIR/module" "$ROOT_DIR/build-module.sh" "$BATS_TEST_TMPDIR/"
	sed -i.bak 's/^versionCode=.*/versionCode=999/' "$BATS_TEST_TMPDIR/module/module.prop"
	run "$BATS_TEST_TMPDIR/build-module.sh"
	[ "$status" -eq 1 ]
	[[ "$output" == *"Version mismatch"* ]]
}
