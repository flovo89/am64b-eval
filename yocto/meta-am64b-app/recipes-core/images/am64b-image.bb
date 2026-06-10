SUMMARY = "SK-AM64B application image with SWUpdate and RPMsg support"

inherit core-image

# Base packages
# debug-tweaks: sets empty root password + allows root SSH with no password.
# Remove for production and replace with a real password or key-based auth.
IMAGE_FEATURES += " \
    ssh-server-openssh \
    debug-tweaks \
    package-management \
    tools-debug \
"

IMAGE_INSTALL:append = " \
    packagegroup-core-full-cmdline \
    swupdate \
    swupdate-www \
    swupdate-client \
    zephyr-r5-firmware \
    rpmsg-demo \
    ethtool \
    iproute2 \
    curl \
    tar \
    gzip \
    python3 \
    python3-pip \
"

# rootfs size is controlled by the WKS fixed-size partition
IMAGE_ROOTFS_EXTRA_SPACE = "0"

# SWUpdate post-install scripts
ROOTFS_POSTPROCESS_COMMAND:append = " configure_swupdate_ab; "

configure_swupdate_ab() {
    # Write out the initial U-Boot env fragment that SWUpdate uses
    install -d ${IMAGE_ROOTFS}/etc/swupdate
    cat > ${IMAGE_ROOTFS}/etc/swupdate/swupdate.cfg << 'EOF'
globals :
{
    postupdatecmd = "/usr/lib/swupdate/post-update.sh";
    no-downgrade = false;
};
EOF
}
