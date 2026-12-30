#ifndef GCU_IDLE_MANAGER_HOST_SHIM_H
#define GCU_IDLE_MANAGER_HOST_SHIM_H

#include <stdbool.h>
#include <stdint.h>

typedef struct { bool connected, plugged; } battery_status_s;
typedef struct { uint8_t reserved[11]; } host_gamepad_config_s;
extern host_gamepad_config_s *gamepad_config;

enum { TP_CONNSTAT_IDLE, TP_CONNSTAT_CONNECTED };
int transport_current_connection(void);
bool battery_init_complete(void);
void battery_get_status(battery_status_s *status);
bool battery_peek_status(battery_status_s *status);
void rgb_set_idle(bool enabled);
void hoja_shutdown(void);
void hoja_deinit(void (*callback)(void));

#endif
