#!/bin/bash
# flash-sd.sh <device> <yocto_deploy_dir>
# Partitions the SD card and writes all boot artefacts + rootfs.
#
# Must be run as root (called via sudo from Makefile).

set -euo pipefail

DEV="${1:?Usage: $0 <device> <yocto_deploy_dir>}"
DEPLOY="${2:?}"

# Partition the card (asks for confirmation inside)
bash "$(dirname "$0")/partition-sd.sh" "$DEV"

if [[ "$DEV" == *mmcblk* ]] || [[ "$DEV" == *loop* ]]; then
    P1="${DEV}p1"; P2="${DEV}p2"
else
    P1="${DEV}1"; P2="${DEV}2"
fi

MNT_BOOT=$(mktemp -d)
MNT_ROOT=$(mktemp -d)
trap 'umount "$MNT_BOOT" 2>/dev/null; umount "$MNT_ROOT" 2>/dev/null; rm -rf "$MNT_BOOT" "$MNT_ROOT"' EXIT

# --- Boot partition ---
mount "$P1" "$MNT_BOOT"

echo "Writing boot artefacts..."
for f in tiboot3.bin tispl.bin u-boot.img uEnv.txt; do
    src=$(find "$DEPLOY" -name "$f" | head -1)
    [ -n "$src" ] || { echo "WARNING: $f not found in $DEPLOY"; continue; }
    cp "$src" "$MNT_BOOT/"
    echo "  $f"
done

# fitImage (contains kernel + DTB)
FITIMG=$(find "$DEPLOY" -name 'fitImage' | head -1)
[ -n "$FITIMG" ] && cp "$FITIMG" "$MNT_BOOT/" && echo "  fitImage"

sync
umount "$MNT_BOOT"

# --- rootfs-a (initial slot) ---
echo "Writing rootfs to slot A (${P2})..."
ROOTFS_GZ=$(find "$DEPLOY" -name '*.rootfs.ext4.gz' | head -1)
ROOTFS_EXT4=$(find "$DEPLOY" -name '*.rootfs.ext4' | head -1)

if [ -n "$ROOTFS_GZ" ]; then
    zcat "$ROOTFS_GZ" | dd of="$P2" bs=4M status=progress
elif [ -n "$ROOTFS_EXT4" ]; then
    dd if="$ROOTFS_EXT4" of="$P2" bs=4M status=progress
else
    echo "ERROR: No rootfs image found in $DEPLOY"
    exit 1
fi
sync

echo ""
echo "SD card ready.  Insert into SK-AM64B and set boot switches:"
echo "  SW3 pins 3-5 = OFF OFF ON  (MMC1/SD card boot)"
echo ""
lsblk -o NAME,SIZE,FSTYPE,LABEL "$DEV"
