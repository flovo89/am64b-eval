FILESEXTRAPATHS:prepend := "${THISDIR}/linux-ti-staging:"

SRC_URI:append = " \
    file://am64b-remoteproc.cfg \
    file://am64b-rpmsg.cfg \
    file://0001-am64b-r5fss0-remoteproc-dts.patch \
"
