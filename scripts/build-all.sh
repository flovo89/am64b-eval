#!/bin/bash
# build-all.sh – convenience wrapper that builds Zephyr then Yocto then SWU.
# Equivalent to 'make all' but with coloured output.

set -euo pipefail
cd "$(dirname "$0")/.."

RED='\033[0;31m'; GRN='\033[0;32m'; YEL='\033[1;33m'; NC='\033[0m'

step() { echo -e "\n${YEL}=== $* ===${NC}"; }
ok()   { echo -e "${GRN}✓ $*${NC}"; }
fail() { echo -e "${RED}✗ $*${NC}"; exit 1; }

# Prerequisites
for cmd in kas west cmake ninja; do
    command -v "$cmd" > /dev/null 2>&1 || fail "Missing dependency: $cmd (install it first)"
done

step "Building Zephyr R5 SMP application"
if ! make zephyr; then
    fail "Zephyr build failed"
fi
ok "Zephyr build complete"

step "Copying Zephyr ELF into Yocto layer"
make copy-zephyr-fw
ok "Zephyr ELF staged"

step "Building Yocto Linux image (this takes a while on first run)"
if ! make yocto; then
    fail "Yocto build failed"
fi
ok "Yocto build complete"

step "Generating SWUpdate bundle"
make swu
ok "SWUpdate bundle ready at swupdate/am64b-update.swu"

echo -e "\n${GRN}All done!${NC}"
echo "  Flash SD:    make flash-sd SD_DEVICE=/dev/sdX"
echo "  OTA update:  swupdate-client -u http://<board-ip>:8080 -i swupdate/am64b-update.swu"
