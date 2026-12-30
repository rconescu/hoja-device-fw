#include <assert.h>
#include <stdbool.h>
#include <stdint.h>
#include <string.h>

#include "idle_manager_host_shim.h"
#include "input/idle_manager.h"

static host_gamepad_config_s config;
host_gamepad_config_s *gamepad_config = &config;
static battery_status_s battery = {.connected = true};
static bool battery_ready = true, peek_ok = true;
static int connection = TP_CONNSTAT_IDLE;
static unsigned shutdowns;

int transport_current_connection(void) { return connection; }
bool battery_init_complete(void) { return battery_ready; }
void battery_get_status(battery_status_s *status) { *status = battery; }
bool battery_peek_status(battery_status_s *status)
{
    *status = battery;
    return peek_ok && status->connected;
}
void rgb_set_idle(bool enabled) { (void)enabled; }
void hoja_shutdown(void) {}
void hoja_deinit(void (*callback)(void))
{
    assert(callback == hoja_shutdown);
    ++shutdowns;
}

static void tick(unsigned seconds)
{
    idle_manager_task((uint64_t)seconds * 1000000u);
}

int main(void)
{
    memcpy(config.reserved, "GID2", 4);
    config.reserved[4] = 44; config.reserved[5] = 1;
    config.reserved[6] = 211; config.reserved[7] = 254;
    config.reserved[8] = 5; config.reserved[9] = 250;
    tick(1);
    tick(300); assert(shutdowns == 0);
    tick(301); assert(shutdowns == 1);

    // Physical input restarts the disconnected timer; a connected host does
    // too, even if the prior eligible period already reached its limit.
    idle_manager_heartbeat(); tick(302);
    tick(601); assert(shutdowns == 1);
    connection = TP_CONNSTAT_CONNECTED; tick(602);
    connection = TP_CONNSTAT_IDLE; tick(603);
    tick(902); assert(shutdowns == 1);
    tick(903); assert(shutdowns == 2);

    battery.plugged = true; tick(904);
    battery.plugged = false; tick(905);
    peek_ok = false;
    tick(1205); assert(shutdowns == 2); // Fresh PMIC failure fails open.
    peek_ok = true;
    tick(1505); assert(shutdowns == 3);

    config.reserved[3] = '1'; tick(1506);
    tick(4000); assert(shutdowns == 3);
    config.reserved[3] = '2';
    battery_ready = false; tick(4001);
    tick(8000); assert(shutdowns == 3);
    return 0;
}
