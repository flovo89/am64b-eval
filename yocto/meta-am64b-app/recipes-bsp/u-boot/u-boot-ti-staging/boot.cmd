# boot.cmd – A/B boot script for SK-AM64B
# Compiled to boot.scr by the U-Boot mkimage tool.
#
# Partition map on /dev/mmcblk1:
#   p1  FAT32   /boot
#   p2  ext4    rootfs-a
#   p3  ext4    rootfs-b
#   p4  ext4    /data

setenv mmcdev 1
setenv bootpart 1
setenv fdtfile k3-am642-sk.dtb

# Determine active rootfs from swupdate env variable (default slot A = part 2)
if test "${swupdate_active}" = "1"; then
    setenv rootpart 3
    setenv rootlabel rootfs-b
else
    setenv swupdate_active 0
    setenv rootpart 2
    setenv rootlabel rootfs-a
fi

echo "Booting from slot ${rootlabel} (mmcblk${mmcdev}p${rootpart})"

# Standard K3 boot via fitImage
setenv bootargs "console=ttyS2,115200n8 \
    root=/dev/mmcblk${mmcdev}p${rootpart} rw rootfstype=ext4 rootwait \
    earlycon=ns16550a,mmio32,0x02800000 \
    k3_r5_rproc=auto \
    swupdate_active=${swupdate_active}"

load mmc ${mmcdev}:${bootpart} ${loadaddr} fitImage
bootm ${loadaddr}#conf-${fdtfile}
