#include <errno.h>
#include <fcntl.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <sys/ioctl.h>
#include <linux/rpmsg.h>

#define RPMSG_DEV   "/dev/rpmsg0"
#define BUF_SIZE    512

/* Open the RPMsg char device, send a message, and print the echo from Zephyr. */
int main(int argc, char *argv[])
{
    const char *dev = (argc > 1) ? argv[1] : RPMSG_DEV;
    char buf[BUF_SIZE];
    ssize_t n;

    int fd = open(dev, O_RDWR);
    if (fd < 0) {
        fprintf(stderr, "open %s: %s\n", dev, strerror(errno));
        return 1;
    }

    /* Set remote endpoint address – must match Zephyr ipc_service endpoint */
    struct rpmsg_endpoint_info info = {
        .name = "am64b-rpmsg",
        .src  = RPMSG_ADDR_ANY,
        .dst  = RPMSG_ADDR_ANY,
    };
    if (ioctl(fd, RPMSG_CREATE_EPT_IOCTL, &info) < 0) {
        perror("RPMSG_CREATE_EPT_IOCTL");
        close(fd);
        return 1;
    }

    const char *msg = "hello from A53";
    printf("TX: %s\n", msg);
    if (write(fd, msg, strlen(msg)) < 0) {
        perror("write");
        close(fd);
        return 1;
    }

    n = read(fd, buf, sizeof(buf) - 1);
    if (n < 0) {
        perror("read");
        close(fd);
        return 1;
    }
    buf[n] = '\0';
    printf("RX: %s\n", buf);

    close(fd);
    return 0;
}
