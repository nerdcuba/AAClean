# AAClean module installer (sourced by Magisk / KernelSU / APatch)
# shellcheck shell=sh disable=SC2034,SC2154

SKIPUNZIP=0
DATA_DIR=/data/adb/aaclean

ui_print "    _        _      ____ _"
ui_print "   / \\      / \\    / ___| | ___  __ _ _ __"
ui_print "  / _ \\    / _ \\  | |   | |/ _ \\/ _\` | '_ \\"
ui_print " / ___ \\  / ___ \\ | |___| |  __/ (_| | | | |"
ui_print "/_/   \\_\\/_/   \\_\\ \\____|_|\\___|\\__,_|_| |_|"
ui_print "  Google Services cleaner for Android 14 · 15 · 16"
ui_print "  by @nerdcuba · github.com/nerdcuba/AAClean"
ui_print ""

if [ "$KSU" = true ]; then
  ui_print "- Root: KernelSU ${KSU_VER:-}"
elif [ "$APATCH" = true ]; then
  ui_print "- Root: APatch ${APATCH_VER:-}"
else
  ui_print "- Root: Magisk ${MAGISK_VER:-}"
fi

if [ "$API" -lt 34 ]; then
  ui_print "! Android API $API: only Android 14-16 (API 34-36) is tested"
fi

mkdir -p "$DATA_DIR/backups"
if [ ! -f "$DATA_DIR/config" ]; then
  printf 'PROFILE=full\nBACKUP=1\nACTION_REBOOT=0\n' >"$DATA_DIR/config"
fi
chmod 700 "$DATA_DIR"

set_perm_recursive "$MODPATH" 0 0 0755 0644
set_perm "$MODPATH/system/bin/aaclean" 0 2000 0755
set_perm "$MODPATH/action.sh" 0 0 0755

ui_print "- Settings and backups: $DATA_DIR"
ui_print "- Action button: tap twice to clean (first tap shows info)"
ui_print "- KernelSU/APatch: open the module to use the WebUI"
ui_print "- Terminal: su -c aaclean help"
