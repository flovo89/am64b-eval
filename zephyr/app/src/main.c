#include <zephyr/kernel.h>
#include <zephyr/logging/log.h>
#include <string.h>
#include "rpmsg_service.h"

LOG_MODULE_REGISTER(main, LOG_LEVEL_INF);

/* Periodic heartbeat – published to Linux every second */
#define HEARTBEAT_INTERVAL_MS   1000

static uint32_t heartbeat_seq;

static void on_linux_message(const void *data, size_t len)
{
	/* Echo received data back to Linux with a prefix */
	char reply[128];
	size_t prefix_len = strlen("R5_ECHO:");
	size_t copy_len   = MIN(len, sizeof(reply) - prefix_len - 1);

	memcpy(reply, "R5_ECHO:", prefix_len);
	memcpy(reply + prefix_len, data, copy_len);
	reply[prefix_len + copy_len] = '\0';

	LOG_INF("Linux→R5: %.*s", (int)len, (const char *)data);

	int ret = rpmsg_service_send(reply, strlen(reply));
	if (ret < 0) {
		LOG_WRN("send failed: %d", ret);
	}
}

/* CPU 1 (second R5 core) entry point in SMP mode */
void z_arm_secondary_cpu_init(void)
{
	LOG_INF("R5 core 1 online (SMP)");
}

int main(void)
{
	LOG_INF("SK-AM64B Zephyr R5 SMP application starting");
	LOG_INF("Running on %d CPU(s)", CONFIG_MP_MAX_NUM_CPUS);

	/* Initialise RPMsg – blocks until Linux binds */
	int ret = rpmsg_service_init(on_linux_message);
	if (ret < 0) {
		LOG_ERR("RPMsg init failed: %d", ret);
		return ret;
	}

	LOG_INF("RPMsg channel established");

	/* Periodic heartbeat loop */
	while (1) {
		char msg[64];
		snprintf(msg, sizeof(msg), "heartbeat:%u:core%u",
		         heartbeat_seq++, arch_curr_cpu()->id);

		ret = rpmsg_service_send(msg, strlen(msg));
		if (ret < 0) {
			LOG_WRN("heartbeat send: %d", ret);
		}
		k_msleep(HEARTBEAT_INTERVAL_MS);
	}

	return 0;
}
