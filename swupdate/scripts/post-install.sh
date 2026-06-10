#!/bin/sh
# post-install.sh – called by SWUpdate after all images are written.
# Flips swupdate_active in U-Boot env so the next boot uses the new slot.

set -e

FWENV_CFG=/etc/fw_env.config

get_active() {
    fw_printenv -c "$FWENV_CFG" swupdate_active 2>/dev/null | cut -d= -f2 || echo "0"
}

active=$(get_active)

if [ "$active" = "0" ]; then
    new_active=1
    echo "Switching boot slot: A → B (partition 3)"
else
    new_active=0
    echo "Switching boot slot: B → A (partition 2)"
fi

fw_setenv -c "$FWENV_CFG" swupdate_active "$new_active"

# Restart the R5 remoteproc so it picks up the new Zephyr firmware
if [ -e /sys/class/remoteproc/remoteproc0/state ]; then
    echo stop  > /sys/class/remoteproc/remoteproc0/state  || true
    sleep 1
    echo start > /sys/class/remoteproc/remoteproc0/state  || true
fi

echo "Update complete – rebooting into slot ${new_active}"
reboot
