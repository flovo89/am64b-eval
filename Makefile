SHELL := /bin/bash
.PHONY: all zephyr yocto swu flash-sd clean help

ZEPHYR_APP_DIR  := zephyr/app
ZEPHYR_BUILD    := zephyr/app/build
ZEPHYR_BOARD    := sk_am64b_r5
ZEPHYR_ELF      := $(ZEPHYR_BUILD)/zephyr/zephyr.elf

YOCTO_KAS_CFG   := yocto/kas/am64b.yml
YOCTO_DEPLOY    := yocto/build/tmp/deploy/images/sk-am64b
SWU_DIR         := swupdate

SD_DEVICE       ?= /dev/mmcblk0

all: zephyr yocto swu

# --------------------------------------------------------------------------
# Zephyr (R5 SMP application)
# --------------------------------------------------------------------------
zephyr: zephyr/.west/config
	cd zephyr && west build -b $(ZEPHYR_BOARD) app -d app/build \
	    -- -DCONFIG_SMP=y

zephyr/.west/config:
	cd zephyr && west init -l app && west update

zephyr-clean:
	rm -rf $(ZEPHYR_BUILD)

# --------------------------------------------------------------------------
# Yocto (A53 Linux)
# --------------------------------------------------------------------------
yocto: copy-zephyr-fw
	kas build $(YOCTO_KAS_CFG)

# Copy Zephyr ELF into the Yocto recipe so it lands in /lib/firmware/
copy-zephyr-fw: $(ZEPHYR_ELF)
	cp $(ZEPHYR_ELF) \
	    yocto/meta-am64b-app/recipes-connectivity/rpmsg-demo/files/am64b-r5-zephyr.elf

$(ZEPHYR_ELF):
	@echo "ERROR: Build Zephyr first with 'make zephyr'" && exit 1

# --------------------------------------------------------------------------
# SWUpdate artefact
# --------------------------------------------------------------------------
swu: yocto
	cd $(SWU_DIR) && bash scripts/gen-swu.sh \
	    $(YOCTO_DEPLOY) \
	    $(SWU_DIR)/sw-description \
	    $(SWU_DIR)/am64b-update.swu

# --------------------------------------------------------------------------
# SD card
# --------------------------------------------------------------------------
flash-sd: yocto
	@echo "Flashing SD card at $(SD_DEVICE) – are you sure? [y/N]" && \
	    read ans && [ "$$ans" = "y" ] && \
	    sudo bash scripts/flash-sd.sh $(SD_DEVICE) $(YOCTO_DEPLOY)

# --------------------------------------------------------------------------
# Misc
# --------------------------------------------------------------------------
clean: zephyr-clean
	rm -f yocto/meta-am64b-app/recipes-connectivity/rpmsg-demo/files/am64b-r5-zephyr.elf
	rm -f swupdate/*.swu

help:
	@echo "Targets:"
	@echo "  all          Build Zephyr, then Yocto, then SWU artefact"
	@echo "  zephyr       Build Zephyr R5 SMP application"
	@echo "  yocto        Build Yocto Linux image (requires Zephyr ELF)"
	@echo "  swu          Generate SWUpdate .swu bundle"
	@echo "  flash-sd     Partition and flash SD_DEVICE (default /dev/mmcblk0)"
	@echo "  clean        Remove build artefacts"
	@echo ""
	@echo "Override SD device:  make flash-sd SD_DEVICE=/dev/sda"
