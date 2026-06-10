#!/bin/bash
# gen-swu.sh <deploy_dir> <sw-description> <output.swu>
#
# Packages a SWUpdate .swu bundle from Yocto deploy artefacts.
# Requires: cpio, gzip

set -euo pipefail

DEPLOY_DIR="${1:?Usage: $0 <deploy_dir> <sw-description> <output.swu>}"
SW_DESC="${2:?}"
OUTPUT_SWU="${3:?}"

WORK_DIR="$(mktemp -d)"
trap 'rm -rf "$WORK_DIR"' EXIT

# Collect files
cp "$SW_DESC" "$WORK_DIR/sw-description"
cp "$(dirname "$SW_DESC")/../scripts/post-install.sh" "$WORK_DIR/post-install.sh"
chmod +x "$WORK_DIR/post-install.sh"

# Rootfs image (must be gzipped ext4)
ROOTFS=$(find "$DEPLOY_DIR" -name '*.rootfs.ext4.gz' | head -1)
[ -n "$ROOTFS" ] || { echo "ERROR: rootfs.ext4.gz not found in $DEPLOY_DIR"; exit 1; }
cp "$ROOTFS" "$WORK_DIR/rootfs.ext4.gz"

# Zephyr ELF
ZEPHYR_ELF="$(dirname "$0")/../../zephyr/app/build/zephyr/zephyr.elf"
[ -f "$ZEPHYR_ELF" ] || { echo "ERROR: $ZEPHYR_ELF not found – run 'make zephyr' first"; exit 1; }
cp "$ZEPHYR_ELF" "$WORK_DIR/am64b-r5-zephyr.elf"

# Build the cpio archive (sw-description must be first)
pushd "$WORK_DIR" > /dev/null
echo sw-description | cpio -o -H crc > "$OLDPWD/$OUTPUT_SWU"
find . ! -name sw-description -type f | cpio -o -H crc -A -F "$OLDPWD/$OUTPUT_SWU"
popd > /dev/null

echo "Generated: $OUTPUT_SWU ($(du -sh "$OUTPUT_SWU" | cut -f1))"
