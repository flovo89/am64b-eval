# SK-AM64B Starter Kit – Project Reference

## Board

- **SoC**: TI AM6442 (AM64x family, HS-FS silicon), PROC100A PCB rev
- **CPU**: 2× Cortex-A53 @ up to 1 GHz; 4× Cortex-R5F (2× MCU domain + 2× Main domain R5FSS0)
- **RAM**: 2 GB LPDDR4 @ 1333 MT/s (de-rated from 1600 MT/s nominal)
- **SD**: MMC1 port (micro-SD), boot switches SW3 pins 3-5 = OFF OFF ON
- **Ethernet**: 2× 1 GbE via DP83867 PHY (RGMII1 PHY addr 0x00, RGMII2 PHY addr 0x01)
- **Console**: MAIN_UART2 via J11/J12 USB bridge (115200 8N1) — /dev/ttyUSBx on host

## Architecture

```
SD card (MMC1)
  p1 FAT32 128 MiB  boot/         ← tiboot3.bin, tispl.bin, u-boot.img, uEnv.txt, fitImage
  p2 ext4   3 GiB   rootfs-a      ← active slot (swupdate_active=0)
  p3 ext4   3 GiB   rootfs-b      ← inactive slot (swupdate_active=1)
  p4 ext4   fill    data/         ← persistent, survives updates

Boot chain (K3 ROM → R5 SPL → A53)
  ROM → tiboot3.bin (R5 SPL + SYSFW) → tispl.bin (ATF+OPTEE+A53 SPL) → u-boot.img → fitImage

Linux (A53)        Zephyr SMP (R5FSS0, split mode, 2 cores)
     │                          │
     │   remoteproc load ELF    │  /lib/firmware/am64b-r5-zephyr.elf
     │◄─────────────────────────┤
     │                          │
     │   RPMsg / VirtIO         │
     │◄────────────────────────►│  shared DDR carveout 0xA0000000
     │  /dev/rpmsg0             │  ipc0 (ipc_service backend)
```

## Build

### Prerequisites

```sh
# Zephyr toolchain
pip install west
# Yocto
pip install kas
# Host build tools
sudo apt install gawk wget git diffstat unzip texinfo gcc build-essential \
     chrpath socat cpio python3 python3-pip python3-pexpect xz-utils \
     debianutils iputils-ping python3-git python3-jinja2 libegl1-mesa \
     libsdl1.2-dev pylint xterm python3-subunit mesa-common-dev zstd liblz4-tool
```

### Commands

```sh
make zephyr          # Build R5 SMP Zephyr app → zephyr/app/build/zephyr/zephyr.elf
make yocto           # Build Linux image (Yocto scarthgap, ~2 h first run)
make swu             # Package SWUpdate bundle → swupdate/am64b-update.swu
make flash-sd SD_DEVICE=/dev/sdX   # Partition + flash SD card
bash scripts/build-all.sh          # All of the above in sequence
```

## Key files

| File | Purpose |
|------|---------|
| `yocto/kas/am64b.yml` | kas manifest – all Yocto layers + local.conf |
| `yocto/meta-am64b-app/conf/machine/sk-am64b.conf` | Machine config (inherits k3-am642-sk) |
| `yocto/meta-am64b-app/wic/am64b-ab.wks` | WIC A/B partition layout |
| `yocto/meta-am64b-app/recipes-bsp/u-boot/u-boot-ti-staging/boot.cmd` | A/B boot script |
| `yocto/meta-am64b-app/recipes-kernel/linux/linux-ti-staging/0001-am64b-r5fss0-remoteproc-dts.patch` | Linux DTS: reserved-memory + remoteproc enable |
| `zephyr/west.yml` | Zephyr west manifest (v3.7.0) |
| `zephyr/boards/arm/sk_am64b_r5/sk_am64b_r5.dts` | R5 board DTS (shared-memory addresses) |
| `zephyr/app/src/rpmsg_service.c` | IPC service / RPMsg endpoint |
| `swupdate/sw-description` | SWUpdate image manifest (A/B selection) |
| `swupdate/scripts/post-install.sh` | Flips swupdate_active after install |

## RPMsg shared memory – addresses MUST stay in sync

| Region | Physical address | Size | Defined in |
|--------|-----------------|------|-----------|
| VirtIO vring 0 | 0xA0000000 | 64 KiB | Linux DTS patch + Zephyr board DTS |
| VirtIO vring 1 | 0xA0010000 | 64 KiB | Linux DTS patch + Zephyr board DTS |
| VirtIO buffer  | 0xA0020000 | 128 KiB | Linux DTS patch + Zephyr board DTS |
| Zephyr code/data | 0xA0040000 | ~15.75 MiB | Linux DTS patch |

If you change any of these, update **all three places**: Linux DTS patch,
`sk_am64b_r5.dts`, and `app.overlay`.

## SWUpdate OTA workflow

```sh
# From any host on the same network:
curl -F "swu=@swupdate/am64b-update.swu" http://<board-ip>:8080/upload
# or via the web UI at http://<board-ip>:8080
# or via swupdate-client:
swupdate-client -u http://<board-ip>:8080 -i swupdate/am64b-update.swu
```

The post-install script flips `swupdate_active` via `fw_setenv` and reboots.
The board `/etc/fw_env.config` must point to the U-Boot env offset on MMC1.

## Known gotchas

1. **SD card pull-ups**: The SK-AM64B PROC100A requires 10 kΩ resistors populated at
   R68, R69, R70, R84, R85, R466 for reliable MMC1 operation.
2. **LPDDR4 data rate**: Nominal 1600 MT/s is unreliable; `k3-am642-sk.conf` in meta-ti-bsp
   de-rates to 1333 MT/s. Do not override.
3. **HS-FS silicon**: The AM6442 on PROC100A is HS-FS (High Security, Field Securable).
   The tiboot3.bin from TI's SDK will work without a signing key, but a production
   build should sign artefacts with a customer key.
4. **remoteproc vs auto-boot**: `ti,start-rproc-on-boot` in the DTS auto-starts the R5.
   If you want manual control, remove that property and use the systemd service.
