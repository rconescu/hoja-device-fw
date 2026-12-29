#ifndef TEST_BATTERY_H
#define TEST_BATTERY_H
#include <stdbool.h>
#include <stdint.h>
typedef struct {
    bool connected, plugged, charging, charging_done;
} battery_status_s;
typedef enum {
    BATTERY_PACK_UNKNOWN, BATTERY_PACK_PRESENT, BATTERY_PACK_ABSENT
} battery_pack_t;
typedef enum {
    BATTERY_SOURCE_EXTERNAL, BATTERY_SOURCE_AUTO, BATTERY_SOURCE_BATTERY
} battery_source_t;
bool battery_driver_set_charge_rate(uint16_t rate_ma);
#endif
