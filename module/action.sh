#!/system/bin/sh
# AAClean — Action button (Magisk 28+, KernelSU, APatch)
# First tap: show diagnostics. Second tap within 60 seconds: clean.

MODDIR=${0%/*}
AACLEAN=$MODDIR/system/bin/aaclean
DATA_DIR=${AACLEAN_DATA_DIR:-/data/adb/aaclean}
ARMED=$DATA_DIR/.armed

echo "AAClean — github.com/nerdcuba/AAClean"

now=$(date +%s)
armed_at=$(cat "$ARMED" 2>/dev/null || echo 0)
case "$armed_at" in '' | *[!0-9]*) armed_at=0 ;; esac

if [ $((now - armed_at)) -le 60 ]; then
  rm -f "$ARMED"
  reboot_flag=""
  [ "$(sed -n 's/^ACTION_REBOOT=//p' "$DATA_DIR/config" 2>/dev/null | tail -n 1)" = 1 ] && reboot_flag="--reboot"
  # shellcheck disable=SC2086
  sh "$AACLEAN" clean $reboot_flag
  exit $?
fi

sh "$AACLEAN" doctor
profile=$(sed -n 's/^PROFILE=//p' "$DATA_DIR/config" 2>/dev/null | tail -n 1)
echo ""
echo "Profile: ${profile:-full} (change it in the WebUI or in $DATA_DIR/config)"
echo ""
echo ">>> Tap Action AGAIN within 60 seconds to clean. <<<"
mkdir -p "$DATA_DIR"
echo "$now" >"$ARMED"
