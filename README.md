# SK-AM64B Starter Kit

Embedded software project for the **TI SK-AM64B evaluation board** (AM6442 SoC, PROC100A rev).

- **Linux** (Yocto scarthgap) on the two Cortex-A53 application cores
- **Zephyr RTOS** (SMP, two cores) on the Main-domain Cortex-R5FSS0
- **RPMsg** IPC channel between Linux and Zephyr over a shared DDR carveout
- **SWUpdate** A/B over-the-air updates delivered via Ethernet

---

## Contents

- [Architecture overview](#architecture-overview)
- [Host setup](#host-setup)
- [Building](#building)
- [Creating an SD card](#creating-an-sd-card)
- [Connecting to the board](#connecting-to-the-board)
- [Performing an OTA update](#performing-an-ota-update)
- [RPMsg usage](#rpmsg-usage)
- [Project layout](#project-layout)
- [Known hardware caveats](#known-hardware-caveats)

---

## Architecture overview

```
┌─────────────────────────────────────────────────────────┐
│  SK-AM64B  (AM6442)                                      │
│                                                          │
│  Cortex-A53 × 2          Cortex-R5FSS0 × 2 (SMP)        │
│  ┌──────────────┐         ┌──────────────────────────┐   │
│  │  Linux       │ RPMsg   │  Zephyr                  │   │
│  │  (Yocto      │◄───────►│  • SMP on both R5 cores  │   │
│  │   scarthgap) │ VirtIO  │  • heartbeat publisher   │   │
│  │              │ /dev/   │  • message echo service  │   │
│  │  SWUpdate    │ rpmsg0  │                          │   │
│  │  :8080       │         │  Loaded by Linux         │   │
│  └──────────────┘         │  remoteproc from         │   │
│         │                 │  /lib/firmware/          │   │
│         │                 └──────────────────────────┘   │
│         │ eth0 (1 GbE)                                    │
└─────────┼───────────────────────────────────────────────┘
          │
     Host / network  ──  swupdate-client / browser
```

### Boot chain

```
ROM  →  tiboot3.bin   (R5 SPL + SYSFW, runs on R5)
     →  tispl.bin     (ATF + OP-TEE + A53 SPL, FIT image)
     →  u-boot.img    (U-Boot proper on A53)
     →  fitImage      (Linux kernel + device tree)
```

### SD card partition layout

| # | Label | Type | Size | Contents |
|---|-------|------|------|----------|
| p1 | `boot` | FAT32 | 128 MiB | tiboot3.bin, tispl.bin, u-boot.img, uEnv.txt, fitImage |
| p2 | `rootfs-a` | ext4 | 3 GiB | Linux rootfs — **active slot** (initial) |
| p3 | `rootfs-b` | ext4 | 3 GiB | Linux rootfs — inactive slot (update target) |
| p4 | `data` | ext4 | remainder | Persistent user data, survives updates |

U-Boot reads the env variable `swupdate_active` to decide which rootfs to boot:
`0` → p2 (rootfs-a), `1` → p3 (rootfs-b).

---

## Host setup

Tested on **Ubuntu 22.04 / 24.04** x86-64. A machine with at least 50 GB of free disk space and 16 GB of RAM is recommended for the Yocto build.

### 1. System packages

```bash
sudo apt update
sudo apt install -y \
    gawk wget git diffstat unzip texinfo gcc build-essential \
    chrpath socat cpio python3 python3-pip python3-pexpect \
    xz-utils debianutils iputils-ping python3-git python3-jinja2 \
    libegl1-mesa libsdl1.2-dev pylint xterm python3-subunit \
    mesa-common-dev zstd liblz4-tool parted dosfstools \
    device-tree-compiler cmake ninja-build
```

### 2. Python tools

```bash
pip install --user kas west
```

Make sure `~/.local/bin` is on your `PATH`:

```bash
echo 'export PATH="$HOME/.local/bin:$PATH"' >> ~/.bashrc
source ~/.bashrc
```

### 3. Zephyr SDK

Download and install the Zephyr SDK (provides the ARM cross-compiler):

```bash
wget https://github.com/zephyrproject-rtos/sdk-ng/releases/download/v0.16.8/zephyr-sdk-0.16.8_linux-x86_64.tar.xz
tar xf zephyr-sdk-0.16.8_linux-x86_64.tar.xz -C ~/
~/zephyr-sdk-0.16.8/setup.sh -t arm-zephyr-eabi
```

### 4. kas

`kas` manages the Yocto layer fetching and `bblayers.conf`/`local.conf` generation. It was installed by pip in step 2. Verify:

```bash
kas --version   # should print 4.x or later
```

### 5. Clone this repository

```bash
git clone <your-repo-url> am64b-starter-kit
cd am64b-starter-kit
```

---

## Building

All build steps are coordinated by the top-level `Makefile`. The mandatory order is **Zephyr first, then Yocto**, because the Zephyr ELF is bundled into the Linux rootfs under `/lib/firmware/`.

### Quick start (everything at once)

```bash
bash scripts/build-all.sh
```

This runs all steps in sequence and prints coloured progress output. On a fast machine with a warm sstate cache, subsequent builds take 10–20 minutes. The first Yocto build downloads ~10 GB of sources and can take 2–4 hours.

### Step by step

#### Step 1 — Zephyr R5 SMP application

```bash
make zephyr
```

- Runs `west init` + `west update` on first invocation (clones Zephyr 3.7.0 and all HAL modules).
- Builds the application at `zephyr/app/` for board `sk_am64b_r5`.
- Output: `zephyr/app/build/zephyr/zephyr.elf`

#### Step 2 — Yocto Linux image

```bash
make yocto
```

- Stages the Zephyr ELF into `meta-am64b-app` so it is packaged into `/lib/firmware/`.
- Runs `kas build yocto/kas/am64b.yml`.
- Fetches and builds: poky, meta-ti-bsp, meta-arm, meta-openembedded, meta-swupdate.
- Output directory: `yocto/build/tmp/deploy/images/sk-am64b/`

Key artefacts produced:

| File | Description |
|------|-------------|
| `tiboot3.bin` | R5 SPL + System Firmware |
| `tispl.bin` | ATF + OP-TEE + A53 SPL FIT image |
| `u-boot.img` | U-Boot for A53 |
| `fitImage` | Linux kernel + device tree |
| `am64b-image-sk-am64b.rootfs.ext4.gz` | Compressed rootfs |
| `am64b-image-sk-am64b.rootfs.wic.gz` | Full SD card image (optional direct flash) |

#### Step 3 — SWUpdate bundle

```bash
make swu
```

- Packages `rootfs.ext4.gz`, `am64b-r5-zephyr.elf`, and `post-install.sh` into a CPIO archive.
- Output: `swupdate/am64b-update.swu`

---

## Creating an SD card

You need a **≥ 8 GB** micro-SD card. The script partitions it and writes all boot artefacts plus the initial rootfs into slot A.

> **Warning:** The following command will erase the entire SD card. Double-check the device path with `lsblk` before running.

```bash
# Insert the SD card. Find its device path:
lsblk

# Flash (replace /dev/sdX with the actual path):
make flash-sd SD_DEVICE=/dev/sdX
```

The script will ask you to type `yes` before writing anything.

What it does:

1. Partitions the card (p1 FAT32 128 MiB, p2 ext4 3 GiB, p3 ext4 3 GiB, p4 ext4 remainder).
2. Formats all four partitions with the correct labels.
3. Copies `tiboot3.bin`, `tispl.bin`, `u-boot.img`, `uEnv.txt`, and `fitImage` to p1.
4. Writes the rootfs image to p2 (slot A).

### Boot switch configuration

Set the DIP switches on the SK-AM64B so the board boots from the SD card (MMC1):

```
SW3 — pins 3, 4, 5:  OFF  OFF  ON
```

All other SW3 pins and all SW2 pins should be in their default positions. Refer to the board User Guide (SPRUIY9C) for the full switch map if needed.

---

## Connecting to the board

### Serial console

Connect a USB cable to connector **J11** on the board (the CP2105 dual-UART bridge). Two virtual serial ports appear on the host. The first is the MAIN domain UART (Linux + U-Boot console):

```bash
# Find the device — usually /dev/ttyUSB0 or /dev/ttyUSB1
ls /dev/ttyUSB*

# Open the console (115200 8N1)
picocom -b 115200 /dev/ttyUSB0
# or
screen /dev/ttyUSB0 115200
```

### Network

Connect an Ethernet cable to **eth0** (either RJ-45 port). The board comes up with a static IP of **`192.168.7.100/24`**, configured via systemd-networkd (`/etc/systemd/network/09-swupdate.network`). Make sure your host has an address on the same subnet (e.g. `192.168.7.1/24`).

Find the board's IP from U-Boot output on the serial console, or from your router's DHCP table, or:

```bash
# From any host on the same subnet:
ping -c1 am64b.local    # if mDNS is available
# or scan:
nmap -sn 192.168.7.0/24
```

SSH is enabled. The image includes the `debug-tweaks` Yocto feature which sets an empty root password and configures sshd to allow it — so you can log in without a password:

```bash
ssh root@192.168.7.100
```

> **Production note:** `debug-tweaks` is not suitable for deployed devices. Before shipping, remove it from `am64b-image.bb` and either set a root password via the `extrausers` class or restrict access to key-based authentication only.

---

## Performing an OTA update

SWUpdate runs as a systemd service on the board and listens on port **8080** over Ethernet. It implements an A/B strategy: the update is always written to the inactive slot, then `swupdate_active` is flipped in U-Boot env and the board reboots into the new slot. The previous slot is untouched and can be recovered manually if the new boot fails.

### 1. Build the update bundle on the host

If you have made code changes, rebuild first:

```bash
make zephyr     # if Zephyr changed
make yocto      # if Linux/Yocto changed
make swu        # always — regenerates the bundle
```

The bundle is at `swupdate/am64b-update.swu`.

### 2. Push the update to the board

**Option A — curl (simplest):**

```bash
curl -F "swu=@swupdate/am64b-update.swu" http://<board-ip>:8080/upload
```

**Option B — Web browser:**

Open `http://<board-ip>:8080` in a browser. The SWUpdate web UI allows you to drag-and-drop the `.swu` file and watch the progress in real time.

**Option C — swupdate-client:**

```bash
# Install on the host if needed:
sudo apt install swupdate-tools   # or build from source

swupdate-client -u http://<board-ip>:8080 -i swupdate/am64b-update.swu
```

### 3. What happens during an update

1. SWUpdate receives the `.swu` bundle over HTTP.
2. Verifies the `sw-description` manifest and hardware compatibility string.
3. Writes the compressed rootfs to the **inactive** partition (p2 or p3).
4. Copies the new Zephyr ELF to `/lib/firmware/am64b-r5-zephyr.elf` on the running system.
5. Runs `post-install.sh`:
   - Calls `fw_setenv swupdate_active <new-slot>` to flip the boot target.
   - Stops and restarts the R5 remoteproc so it immediately loads the new firmware.
   - Issues `reboot`.
6. On the next boot U-Boot reads `swupdate_active` and mounts the newly written rootfs.

### 4. Verifying the update

After reboot, log in via SSH or serial and check:

```bash
# Confirm which slot is running
fw_printenv swupdate_active

# Check the rootfs version / build timestamp
cat /etc/os-release

# Confirm Zephyr firmware version (if version string is embedded)
strings /lib/firmware/am64b-r5-zephyr.elf | grep "zephyr_version"
```

### 5. Manual slot rollback

If the new slot does not boot, interrupt U-Boot on the serial console (press any key during the countdown) and type:

```
=> setenv swupdate_active 0
=> saveenv
=> boot
```

---

## RPMsg usage

Once Linux has booted and the `zephyr-r5.service` systemd unit has started, the R5 remoteproc loads the Zephyr ELF and the RPMsg channel comes up automatically. A character device `/dev/rpmsg0` appears on the Linux side.

### Testing with the built-in demo

The `rpmsg_test` utility is included in the image:

```bash
# On the board (as root):
rpmsg_test /dev/rpmsg0
# TX: hello from A53
# RX: R5_ECHO:hello from A53
```

The Zephyr application also sends a `heartbeat:<seq>:core<N>` message every second. You can read those with:

```bash
cat /dev/rpmsg0
```

### From your own application

Open `/dev/rpmsg0` as a regular file descriptor and use `read()`/`write()`. The endpoint name `am64b-rpmsg` must match the name registered in `zephyr/app/src/rpmsg_service.c`:

```c
struct rpmsg_endpoint_info info = {
    .name = "am64b-rpmsg",
    .src  = RPMSG_ADDR_ANY,
    .dst  = RPMSG_ADDR_ANY,
};
ioctl(fd, RPMSG_CREATE_EPT_IOCTL, &info);
```

### Remoteproc manual control

```bash
# Check state
cat /sys/class/remoteproc/remoteproc0/state

# Stop R5
echo stop  > /sys/class/remoteproc/remoteproc0/state

# Reload firmware and start
echo start > /sys/class/remoteproc/remoteproc0/state
```

---

## Project layout

```
am64b-starter-kit/
│
├── Makefile                         Top-level build orchestration
├── scripts/
│   ├── build-all.sh                 Full build + bundle in one command
│   ├── partition-sd.sh              Partitions and formats the SD card
│   └── flash-sd.sh                  Writes boot artefacts and rootfs to SD
│
├── yocto/
│   ├── kas/am64b.yml                kas manifest — layers, branches, local.conf
│   └── meta-am64b-app/              Custom Yocto layer
│       ├── conf/
│       │   ├── layer.conf
│       │   └── machine/sk-am64b.conf  Inherits k3-am642-sk, adds A/B WKS
│       ├── wic/am64b-ab.wks          A/B + data partition recipe
│       ├── recipes-bsp/u-boot/       boot.cmd A/B script, uEnv.txt template
│       ├── recipes-kernel/linux/     remoteproc + rpmsg Kconfig; DTS patch
│       ├── recipes-support/swupdate/ swupdate.cfg, network config
│       └── recipes-connectivity/
│           └── rpmsg-demo/           Delivers Zephyr ELF + rpmsg_test binary
│
├── zephyr/
│   ├── west.yml                     West manifest (Zephyr 3.7.0)
│   ├── boards/arm/sk_am64b_r5/      Board definition
│   │   ├── sk_am64b_r5.dts          R5 DTS — shared-mem addresses, IPC node
│   │   ├── sk_am64b_r5_defconfig    SMP, IPC service, UART defaults
│   │   └── ...
│   └── app/
│       ├── CMakeLists.txt
│       ├── prj.conf
│       ├── app.overlay              Confirms IPC chosen nodes
│       └── src/
│           ├── main.c               SMP main + heartbeat loop
│           ├── rpmsg_service.c      ipc_service wrapper
│           └── rpmsg_service.h
│
└── swupdate/
    ├── sw-description               Image manifest (A/B slot selection)
    └── scripts/
        ├── gen-swu.sh               Packages the .swu bundle
        └── post-install.sh          Flips swupdate_active, reboots
```

---

## Known hardware caveats

| Issue | Detail |
|-------|--------|
| **SD card pull-ups** | PROC100A boards require 10 kΩ resistors at R68, R69, R70, R84, R85, R466 for reliable MMC1 operation. Check these are populated before debugging SD boot failures. |
| **LPDDR4 data rate** | The nominal 1600 MT/s is unreliable on this silicon. `k3-am642-sk.conf` in meta-ti-bsp de-rates to 1333 MT/s. Do not override. |
| **HS-FS silicon** | The AM6442 is High Security – Field Securable. `tiboot3.bin` works unsigned in HS-FS mode, but a production device should be fused with a customer key and all boot artefacts signed. |
| **R5FSS0 split mode** | Both R5 cores run in split (non-lockstep) mode so Zephyr SMP can schedule across them. This is set in the TI SYSFW board configuration. Do not enable lockstep without updating the Zephyr SMP config. |
| **Minimum SD card size** | The A/B layout requires at least 6.5 GiB. Use an **8 GB or larger** card. |
