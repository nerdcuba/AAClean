#!/system/bin/sh
# Backups in /data/adb/aaclean/backups are kept on purpose so they can still be
# restored with the PC script. Delete that folder by hand if you do not need them.
rm -f /data/adb/aaclean/.armed
rm -rf /data/local/tmp/aaclean-dev
