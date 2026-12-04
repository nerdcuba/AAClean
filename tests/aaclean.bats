#!/usr/bin/env bats
# Test suite for aclean.sh. Run with: bats tests/

setup() {
	SCRIPT="$BATS_TEST_DIRNAME/../aclean.sh"
	export AACLEAN_ADB="$BATS_TEST_DIRNAME/fake-adb"
	export FAKE_ADB_LOG="$BATS_TEST_TMPDIR/adb.log"
	export FAKE_FIXTURES="$BATS_TEST_TMPDIR/fixtures"
	export FAKE_PUSH_DIR="$BATS_TEST_TMPDIR/pushed"
	export AACLEAN_WAIT_TIMEOUT=3
	unset ANDROID_SERIAL NO_COLOR
	: >"$FAKE_ADB_LOG"
	mkdir -p "$FAKE_FIXTURES"
	cp "$BATS_TEST_DIRNAME/fixtures/ssaid.xml" "$FAKE_FIXTURES/ssaid.xml"
	if command -v sqlite3 >/dev/null 2>&1; then
		sqlite3 "$FAKE_FIXTURES/gservices.db" \
			"create table main (name text primary key, value text);
			 insert into main values ('android_id', '3909015577711093839');"
	fi
	cd "$BATS_TEST_TMPDIR" || exit 1
}

adb_log() { cat "$FAKE_ADB_LOG"; }

# Fails if any adb call matches the pattern (a bare "! cmd" does not fail in bats).
refute_log() {
	if grep -q -- "$1" "$FAKE_ADB_LOG"; then
		echo "unexpected adb call matching: $1" >&2
		grep -- "$1" "$FAKE_ADB_LOG" >&2
		return 1
	fi
}

# Fails if the file contains the pattern.
refute_grep() {
	if grep -q -- "$1" "$2"; then
		echo "unexpected match for $1 in $2" >&2
		return 1
	fi
}

# Loads the script's functions without running main.
load_script() {
	# shellcheck disable=SC1090
	AACLEAN_SOURCE_ONLY=1 source "$SCRIPT"
	reset_options
	# shellcheck disable=SC2034
	OPT_HELP=0
	# shellcheck disable=SC2034
	OPT_VERSION=0
}

# --------------------------------------------------------------------------
# Unit tests
# --------------------------------------------------------------------------

@test "default profile selects gsf gms vending" {
	load_script
	parse_args
	[ "$(selected_steps)" = "gsf gms vending" ]
}

@test "profile notifications selects gsf gms" {
	load_script
	parse_args --profile notifications
	[ "$(selected_steps)" = "gsf gms" ]
}

@test "--only and --skip combine and keep canonical order" {
	load_script
	parse_args --only vending,gsf,gms --skip=gms
	[ "$(selected_steps)" = "gsf vending" ]
}

@test "unknown step is rejected" {
	load_script
	run parse_args --only gsf,foo
	[ "$status" -ne 0 ]
	[[ "$output" == *"Unknown step 'foo'"* ]]
}

@test "unknown profile is rejected" {
	load_script
	run parse_args -p everything
	[ "$status" -ne 0 ]
}

@test "option without value is rejected" {
	load_script
	run parse_args --serial
	[ "$status" -ne 0 ]
	[[ "$output" == *"requires a value"* ]]
}

@test "--ssaid validates package names" {
	load_script
	run parse_args --ssaid 'bad;name'
	[ "$status" -ne 0 ]
	run parse_args --ssaid android
	[ "$status" -ne 0 ]
	parse_args --ssaid com.example.app
	[ "$OPT_SSAID" = com.example.app ]
}

@test "--no-root cannot be combined with root-only modes" {
	load_script
	run parse_args --no-root --ssaid all
	[ "$status" -ne 0 ]
	run parse_args --no-root --backup-only
	[ "$status" -ne 0 ]
}

@test "modes cannot be combined" {
	load_script
	run parse_args --doctor --backup-only
	[ "$status" -ne 0 ]
}

@test "ssaid_edit changes only the target app" {
	load_script
	ssaid_edit com.example.app abcdefabcdefabcd <"$FAKE_FIXTURES/ssaid.xml" >out.xml 3>count
	[ "$(cat count)" = 1 ]
	grep -q 'value="abcdefabcdefabcd" package="com.example.app" defaultValue="abcdefabcdefabcd"' out.xml
	grep -q 'value="2222222222222222" package="com.example.app2"' out.xml
	grep -q 'name="userkey" value="0011' out.xml
	grep -q '<settings version="-1">' out.xml
	grep -q '</settings>' out.xml
}

@test "ssaid_edit all removes every entry and the user key" {
	load_script
	ssaid_edit all <"$FAKE_FIXTURES/ssaid.xml" >out.xml 3>count
	[ "$(cat count)" = 3 ]
	refute_grep '<setting ' out.xml
	grep -q "<?xml" out.xml
	grep -q '<settings version="-1">' out.xml
	grep -q '</settings>' out.xml
}

@test "ssaid_edit works when the XML is on a single line" {
	load_script
	tr -d '\n' <"$FAKE_FIXTURES/ssaid.xml" >one.xml
	ssaid_edit com.example.app2 ffffffffffffffff <one.xml >out.xml 3>count
	[ "$(cat count)" = 1 ]
	grep -q 'value="ffffffffffffffff" package="com.example.app2"' out.xml
	grep -q 'value="1111111111111111" package="com.example.app"' out.xml
	grep -q '</settings>' out.xml
}

@test "format_gsf_id shows decimal and hex" {
	load_script
	[ "$(format_gsf_id 3909015577711093839)" = "3909015577711093839 (hex 363f9cf502f0284f)" ]
	[ "$(format_gsf_id '')" = unknown ]
}

@test "rand_hex returns the requested length" {
	load_script
	[[ "$(rand_hex 8)" =~ ^[0-9a-f]{16}$ ]]
}

# --------------------------------------------------------------------------
# Command line / device selection
# --------------------------------------------------------------------------

@test "--version and --help" {
	run "$SCRIPT" --version
	[ "$status" -eq 0 ]
	[[ "$output" == "AAClean "* ]]
	run "$SCRIPT" --help
	[ "$status" -eq 0 ]
	[[ "$output" == *"--dry-run"* ]]
}

@test "bad option exits with code 2" {
	run "$SCRIPT" --nope
	[ "$status" -eq 2 ]
}

@test "missing adb is reported" {
	AACLEAN_ADB=/nonexistent/adb run "$SCRIPT" --yes
	[ "$status" -eq 1 ]
	[[ "$output" == *"adb not found"* ]]
}

@test "no device connected" {
	FAKE_DEVICES="" run "$SCRIPT" --yes
	[ "$status" -eq 1 ]
	[[ "$output" == *"No Android device found"* ]]
}

@test "unauthorized device" {
	FAKE_DEVICES="ABC123 unauthorized" run "$SCRIPT" --yes
	[ "$status" -eq 1 ]
	[[ "$output" == *"not authorized"* ]]
}

@test "several devices without --serial fail in non-interactive mode" {
	FAKE_DEVICES="AAA device;BBB device" run "$SCRIPT" --yes
	[ "$status" -eq 2 ]
	[[ "$output" == *"--serial"* ]]
	[[ "$output" == *"AAA"* ]]
	[[ "$output" == *"BBB"* ]]
}

@test "--serial selects the device for every adb call" {
	FAKE_DEVICES="AAA device;BBB device" run "$SCRIPT" --serial BBB --yes --no-backup
	[ "$status" -eq 0 ]
	refute_log '^adb shell'
	adb_log | grep -q '^adb -s BBB shell su -c .pm clear com.google.android.gsf.'
}

@test "unknown --serial fails" {
	run "$SCRIPT" --serial ZZZ --yes
	[ "$status" -eq 1 ]
	[[ "$output" == *"'ZZZ' not found"* ]]
}

@test "ANDROID_SERIAL is honoured" {
	FAKE_DEVICES="AAA device;BBB device" ANDROID_SERIAL=AAA run "$SCRIPT" --yes --no-backup
	[ "$status" -eq 0 ]
	adb_log | grep -q '^adb -s AAA shell su -c .pm clear'
}

@test "without a terminal and without --yes it refuses to run" {
	run "$SCRIPT" </dev/null
	[ "$status" -eq 2 ]
	[[ "$output" == *"--yes"* ]]
	refute_log 'pm clear'
}

# --------------------------------------------------------------------------
# Clean
# --------------------------------------------------------------------------

@test "full clean: backup, pm clear with su, reboot" {
	run "$SCRIPT" --yes
	[ "$status" -eq 0 ]
	adb_log | grep -q "shell su -c 'pm clear com.google.android.gsf'"
	adb_log | grep -q "shell su -c 'pm clear com.google.android.gms'"
	adb_log | grep -q "shell su -c 'pm clear com.android.vending'"
	adb_log | grep -q ' reboot$'
	backup=$(ls -d aaclean-backups/ABC123_*)
	[ -f "$backup/aaclean-backup.txt" ]
	[ -s "$backup/gsf-databases.tar" ]
	[ -s "$backup/settings_ssaid.xml" ]
	grep -q '^serial=ABC123$' "$backup/aaclean-backup.txt"
	[[ "$output" == *"3 ok, 0 failed, 0 skipped"* ]]
	[[ "$output" == *"--restore"* ]]
	[[ "$output" == *"not certified"* ]]
}

@test "GSF ID is read before cleaning and stored in the backup" {
	command -v sqlite3 >/dev/null || skip "sqlite3 not installed"
	run "$SCRIPT" --yes
	[ "$status" -eq 0 ]
	[[ "$output" == *"GSF ID before"*"3909015577711093839 (hex 363f9cf502f0284f)"* ]]
	grep -q '^gsf_id=3909015577711093839$' aaclean-backups/ABC123_*/aaclean-backup.txt
}

@test "--backup DIR is used for the automatic backup" {
	run "$SCRIPT" --yes --backup mybackup
	[ "$status" -eq 0 ]
	[ -f mybackup/aaclean-backup.txt ]
}

@test "--dry-run changes nothing" {
	run "$SCRIPT" --dry-run
	[ "$status" -eq 0 ]
	refute_log 'pm clear'
	refute_log ' reboot$'
	refute_log ' push '
	[ ! -d aaclean-backups ]
	[[ "$output" == *"would run: pm clear com.google.android.gsf"* ]]
	[[ "$output" == *"would reboot"* ]]
}

@test "a failing pm clear is reported and exits 3" {
	FAKE_CLEAR_FAIL=com.google.android.gms run "$SCRIPT" --yes --no-backup
	[ "$status" -eq 3 ]
	[[ "$output" == *"[FAIL] Google Play Services"*"protected package"* ]]
	[[ "$output" == *"2 ok, 1 failed, 0 skipped"* ]]
}

@test "missing package is skipped" {
	FAKE_PKGS="com.google.android.gsf com.google.android.gms" run "$SCRIPT" --yes --no-backup
	[ "$status" -eq 0 ]
	[[ "$output" == *"[SKIP] Google Play Store"* ]]
	refute_log 'pm clear com.android.vending'
}

@test "--only vending clears just the Play Store" {
	run "$SCRIPT" --yes --no-backup --only vending
	[ "$status" -eq 0 ]
	[ "$(adb_log | grep -c 'pm clear')" -eq 1 ]
	adb_log | grep -q 'pm clear com.android.vending'
	[[ "$output" != *"not certified"* ]]
}

@test "--no-reboot does not reboot" {
	run "$SCRIPT" --yes --no-backup --no-reboot
	[ "$status" -eq 0 ]
	refute_log ' reboot$'
	[[ "$output" == *"Reboot skipped"* ]]
}

@test "--wait waits for the device after reboot" {
	run "$SCRIPT" --yes --no-backup --wait
	[ "$status" -eq 0 ]
	adb_log | grep -q 'wait-for-device'
	[[ "$output" == *"Device booted"* ]]
}

@test "no root: refuses and suggests --no-root" {
	FAKE_ROOT=0 run "$SCRIPT" --yes
	[ "$status" -eq 1 ]
	[[ "$output" == *"--no-root"* ]]
	refute_log 'pm clear'
}

@test "--no-root clears without su and without backup" {
	FAKE_ROOT=0 run "$SCRIPT" --yes --no-root
	[ "$status" -eq 0 ]
	adb_log | grep -q "shell pm clear com.google.android.gsf"
	refute_log "su -c 'pm clear"
	[ ! -d aaclean-backups ]
	[[ "$output" == *"cannot be undone"* ]]
}

@test "old Android version shows a warning" {
	FAKE_SDK=30 FAKE_RELEASE=11 run "$SCRIPT" --yes --no-backup
	[ "$status" -eq 0 ]
	[[ "$output" == *"older than Android 14"* ]]
}

@test "--log writes the output to a file" {
	run "$SCRIPT" --yes --no-backup --log run.log
	[ "$status" -eq 0 ]
	grep -q '3 ok, 0 failed' run.log
}

@test "NO_COLOR and non-tty output have no escape codes" {
	NO_COLOR=1 run "$SCRIPT" --yes --no-backup
	[[ "$output" != *$'\033['* ]]
}

# --------------------------------------------------------------------------
# SSAID
# --------------------------------------------------------------------------

@test "--ssaid PKG writes a new ID for that app with xml2abx" {
	run "$SCRIPT" --yes --no-backup --only gms --ssaid com.example.app
	[ "$status" -eq 0 ]
	adb_log | grep -q 'abx2xml /data/system/users/0/settings_ssaid.xml'
	adb_log | grep -q 'xml2abx /data/local/tmp/aaclean/ssaid.new.xml'
	adb_log | grep -q "am force-stop com.example.app"
	new=$(grep -o 'value="[0-9a-f]*" package="com.example.app"' "$FAKE_PUSH_DIR/ssaid.new.xml" | cut -d'"' -f2)
	[[ "$new" =~ ^[0-9a-f]{16}$ ]]
	[ "$new" != 1111111111111111 ]
	grep -q 'value="2222222222222222" package="com.example.app2"' "$FAKE_PUSH_DIR/ssaid.new.xml"
	[[ "$output" == *"new ID $new"* ]]
}

@test "--ssaid with plain XML file does not use xml2abx" {
	FAKE_SSAID_ABX=0 run "$SCRIPT" --yes --no-backup --only gms --ssaid com.example.app
	[ "$status" -eq 0 ]
	refute_log 'xml2abx'
	adb_log | grep -q 'cp /data/local/tmp/aaclean/ssaid.new.xml'
}

@test "--ssaid all removes every entry" {
	run "$SCRIPT" --yes --no-backup --only gms --ssaid all
	[ "$status" -eq 0 ]
	refute_grep '<setting ' "$FAKE_PUSH_DIR/ssaid.new.xml"
	[[ "$output" == *"3 entries removed"* ]]
}

@test "--ssaid for an app without an entry is skipped" {
	run "$SCRIPT" --yes --no-backup --only gms --ssaid com.not.there
	[ "$status" -eq 0 ]
	[[ "$output" == *"[SKIP] Android ID (SSAID) of com.not.there"* ]]
	[ ! -f "$FAKE_PUSH_DIR/ssaid.new.xml" ]
}

@test "--ssaid write failure exits 3" {
	FAKE_WRITE_FAIL=1 run "$SCRIPT" --yes --no-backup --only gms --ssaid com.example.app
	[ "$status" -eq 3 ]
	[[ "$output" == *"could not write"* ]]
}

@test "--ssaid in dry-run pushes nothing" {
	run "$SCRIPT" --dry-run --ssaid com.example.app
	[ "$status" -eq 0 ]
	[ ! -d "$FAKE_PUSH_DIR" ]
	[[ "$output" == *"would change 1 entry"* ]]
}

# --------------------------------------------------------------------------
# Doctor / backup / restore
# --------------------------------------------------------------------------

@test "--doctor shows info and changes nothing" {
	run "$SCRIPT" --doctor
	[ "$status" -eq 0 ]
	[[ "$output" == *"Google Pixel 8"* ]]
	[[ "$output" == *"27.0:MAGISKSU"* ]]
	[[ "$output" == *"com.google.android.gms 24.49.33"* ]]
	[[ "$output" == *"abx, 2 app entries"* ]]
	refute_log 'pm clear'
	refute_log ' reboot$'
}

@test "--doctor works without root" {
	FAKE_ROOT=0 run "$SCRIPT" --doctor
	[ "$status" -eq 0 ]
	[[ "$output" == *"Root"*"no"* ]]
	[[ "$output" == *"needs root"* ]]
}

@test "--backup-only makes a backup and nothing else" {
	run "$SCRIPT" --backup-only --backup bk
	[ "$status" -eq 0 ]
	[ -f bk/aaclean-backup.txt ]
	refute_log 'pm clear'
	refute_log ' reboot$'
}

@test "--restore pushes the backup and reboots" {
	run "$SCRIPT" --backup-only --backup bk
	: >"$FAKE_ADB_LOG"
	run "$SCRIPT" --restore bk --yes
	[ "$status" -eq 0 ]
	[ -f "$FAKE_PUSH_DIR/gsf-databases.tar" ]
	[ -f "$FAKE_PUSH_DIR/settings_ssaid.xml" ]
	adb_log | grep -q 'tar -xf /data/local/tmp/aaclean/gsf-databases.tar'
	adb_log | grep -q ' reboot$'
	[[ "$output" == *"GSF databases restored"* ]]
	[[ "$output" == *"(SSAID) restored"* ]]
}

@test "--restore rejects a directory that is not a backup" {
	mkdir notabackup
	run "$SCRIPT" --restore notabackup --yes
	[ "$status" -eq 1 ]
	[[ "$output" == *"Not an AAClean backup"* ]]
}

@test "--restore warns when the backup is from another device" {
	run "$SCRIPT" --backup-only --backup bk
	sed -i.bak 's/^serial=.*/serial=OTHER/' bk/aaclean-backup.txt
	run "$SCRIPT" --restore bk --yes --no-reboot
	[ "$status" -eq 0 ]
	[[ "$output" == *"another device (OTHER)"* ]]
}
