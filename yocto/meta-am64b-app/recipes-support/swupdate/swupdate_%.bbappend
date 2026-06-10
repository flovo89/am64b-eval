FILESEXTRAPATHS:prepend := "${THISDIR}/files:"

SRC_URI:append = " \
    file://swupdate.cfg \
    file://09-swupdate.network \
    file://swupdate.service \
"

# Build with Mongoose web server for the HTTP progress interface
PACKAGECONFIG:append = " mongoose"

do_install:append() {
    # Network configuration (static IP on eth0 for initial recovery)
    install -d ${D}${sysconfdir}/systemd/network
    install -m 0644 ${WORKDIR}/09-swupdate.network \
        ${D}${sysconfdir}/systemd/network/

    # Override swupdate.cfg
    install -m 0644 ${WORKDIR}/swupdate.cfg ${D}${sysconfdir}/swupdate/

    # Enable the service
    install -d ${D}${sysconfdir}/systemd/system/multi-user.target.wants
    ln -sf ${systemd_unitdir}/system/swupdate.service \
        ${D}${sysconfdir}/systemd/system/multi-user.target.wants/swupdate.service
}

FILES:${PN}:append = " \
    ${sysconfdir}/systemd/network/09-swupdate.network \
"
