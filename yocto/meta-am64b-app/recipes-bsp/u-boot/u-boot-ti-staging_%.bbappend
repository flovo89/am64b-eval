FILESEXTRAPATHS:prepend := "${THISDIR}/u-boot-ti-staging:"

SRC_URI:append = " \
    file://boot.cmd \
    file://uEnv.txt.template \
"

do_compile:append() {
    # Compile the boot script into a U-Boot image
    ${B}/tools/mkimage -C none -A arm -T script \
        -d ${WORKDIR}/boot.cmd ${WORKDIR}/boot.scr
}

do_deploy:append() {
    install -m 0644 ${WORKDIR}/boot.scr ${DEPLOYDIR}/
    install -m 0644 ${WORKDIR}/uEnv.txt.template ${DEPLOYDIR}/uEnv.txt
}
