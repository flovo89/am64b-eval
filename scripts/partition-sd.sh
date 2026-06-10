#!/bin/bash
# partition-sd.sh <device>
# Creates the A/B SD card partition layout for SK-AM64B.
# Partition scheme:
#   p1  FAT32  128 MiB  boot (tiboot3, tispl, u-boot, uEnv.txt)
#   p2  ext4   3 GiB    rootfs-a
#   p3  ext4   3 GiB    rootfs-b
#   p4  ext4   fill     data (persistent)

set -euo pipefail

DEV="${1:?Usage: $0 <device>  (e.g. /dev/sda or /dev/mmcblk0)}"

if [ ! -b "$DEV" ]; then
    echo "ERROR: $DEV is not a block device"
    exit 1
fi

echo "WARNING: This will DESTROY all data on $DEV"
read -r -p "Type 'yes' to continue: " confirm
[ "$confirm" = "yes" ] || { echo "Aborted."; exit 0; }

umount "${DEV}"* 2>/dev/null || true

# Zero out the first 1 MiB (clears any existing partition table / boot records)
dd if=/dev/zero of="$DEV" bs=1M count=1 status=progress

parted -s "$DEV" \
    mklabel msdos \
    mkpart primary fat32    4MiB   132MiB \
    mkpart primary ext4   132MiB  3204MiB \
    mkpart primary ext4  3204MiB  6276MiB \
    mkpart primary ext4  6276MiB  100%    \
    set 1 boot on

# Figure out partition naming (mmcblkXpY vs sdXY)
if [[ "$DEV" == *mmcblk* ]] || [[ "$DEV" == *loop* ]]; then
    P1="${DEV}p1"; P2="${DEV}p2"; P3="${DEV}p3"; P4="${DEV}p4"
else
    P1="${DEV}1"; P2="${DEV}2"; P3="${DEV}3"; P4="${DEV}4"
fi

mkfs.vfat -F 32 -n boot     "$P1"
mkfs.ext4 -L rootfs-a -F    "$P2"
mkfs.ext4 -L rootfs-b -F    "$P3"
mkfs.ext4 -L data -F        "$P4"

echo "Partitioning complete:"
lsblk -o NAME,SIZE,FSTYPE,LABEL "$DEV"
