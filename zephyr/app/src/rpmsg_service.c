#include <zephyr/kernel.h>
#include <zephyr/logging/log.h>
#include <zephyr/ipc/ipc_service.h>
#include <zephyr/device.h>
#include "rpmsg_service.h"

LOG_MODULE_REGISTER(rpmsg_service, LOG_LEVEL_DBG);

static struct ipc_ept   ept;
static rpmsg_rx_cb_t    user_rx_cb;
static bool             is_bound;

K_SEM_DEFINE(bound_sem, 0, 1);

static void ep_bound(void *priv)
{
	is_bound = true;
	k_sem_give(&bound_sem);
	LOG_INF("RPMsg endpoint bound to Linux host");
}

static void ep_unbound(void *priv)
{
	is_bound = false;
	LOG_WRN("RPMsg endpoint unbound");
}

static void ep_recv(const void *data, size_t len, void *priv)
{
	LOG_DBG("RX %zu bytes", len);
	if (user_rx_cb) {
		user_rx_cb(data, len);
	}
}

static const struct ipc_ept_cfg ep_cfg = {
	.name = "am64b-rpmsg",   /* must match Linux rpmsg_chrdev channel name */
	.cb   = {
		.bound    = ep_bound,
		.unbound  = ep_unbound,
		.received = ep_recv,
	},
};

int rpmsg_service_init(rpmsg_rx_cb_t rx_callback)
{
	const struct device *ipc_dev = DEVICE_DT_GET(DT_NODELABEL(ipc0));
	int ret;

	user_rx_cb = rx_callback;

	if (!device_is_ready(ipc_dev)) {
		LOG_ERR("IPC device not ready");
		return -ENODEV;
	}

	ret = ipc_service_open_instance(ipc_dev);
	if (ret < 0 && ret != -EALREADY) {
		LOG_ERR("ipc_service_open_instance: %d", ret);
		return ret;
	}

	ret = ipc_service_register_endpoint(ipc_dev, &ept, &ep_cfg);
	if (ret < 0) {
		LOG_ERR("ipc_service_register_endpoint: %d", ret);
		return ret;
	}

	/* Block until Linux binds its end (remoteproc has started) */
	k_sem_take(&bound_sem, K_FOREVER);
	return 0;
}

int rpmsg_service_send(const void *data, size_t len)
{
	if (!is_bound) {
		return -ENOTCONN;
	}
	return ipc_service_send(&ept, data, len);
}

bool rpmsg_service_is_bound(void)
{
	return is_bound;
}
