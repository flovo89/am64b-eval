SUMMARY = "RPMsg userspace demo and Zephyr R5 firmware delivery"
LICENSE = "MIT"
LIC_FILES_CHKSUM = "file://${COMMON_LICENSE_DIR}/MIT;md5=0835ade698e0bcf8506ecda2f7b4f302"

SRC_URI = " \
    file://rpmsg_test.c \
    file://am64b-r5-zephyr.elf \
    file://zephyr-r5.service \
"

S = "${WORKDIR}"

inherit systemd

SYSTEMD_SERVICE:${PN} = "zephyr-r5.service"
SYSTEMD_AUTO_ENABLE:${PN} = "enable"

do_compile() {
    ${CC} ${CFLAGS} ${LDFLAGS} -o rpmsg_test rpmsg_test.c
}

do_install() {
    install -d ${D}${bindir}
    install -m 0755 ${S}/rpmsg_test ${D}${bindir}/

    # Zephyr ELF – loaded by Linux remoteproc into R5FSS0
    install -d ${D}/lib/firmware
    install -m 0644 ${WORKDIR}/am64b-r5-zephyr.elf \
        ${D}/lib/firmware/am64b-r5-zephyr.elf

    # Systemd service to start remoteproc after boot
    install -d ${D}${systemd_unitdir}/system
    install -m 0644 ${WORKDIR}/zephyr-r5.service \
        ${D}${systemd_unitdir}/system/
}

FILES:${PN} = " \
    ${bindir}/rpmsg_test \
    /lib/firmware/am64b-r5-zephyr.elf \
    ${systemd_unitdir}/system/zephyr-r5.service \
"
