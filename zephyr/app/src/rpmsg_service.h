#pragma once
#include <stddef.h>

typedef void (*rpmsg_rx_cb_t)(const void *data, size_t len);

int  rpmsg_service_init(rpmsg_rx_cb_t rx_callback);
int  rpmsg_service_send(const void *data, size_t len);
bool rpmsg_service_is_bound(void);
