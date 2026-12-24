#ifndef GCU_R4K_STANDBY_H
#define GCU_R4K_STANDBY_H

#include <stdbool.h>
#include <stdint.h>

// Time is in milliseconds since entering the diagnostic loop.
enum { STANDBY_LIMIT_MS = 20000, STANDBY_SAMPLE_MS = 10 };

typedef enum {
    STANDBY_WAIT, STANDBY_HOME, STANDBY_POWER, STANDBY_NO_VIN,
    STANDBY_TIMEOUT, STANDBY_HOME_HELD,
} standby_result_t;

typedef enum {
    STANDBY_SOURCE_UNKNOWN,
    STANDBY_SOURCE_USB,
    STANDBY_SOURCE_BATTERY,
} standby_source_t;

static inline standby_source_t standby_source(bool pmic_read_ok, uint8_t status)
{
    if (!pmic_read_ok)
        return STANDBY_SOURCE_UNKNOWN;
    return status & 1u ? STANDBY_SOURCE_USB : STANDBY_SOURCE_BATTERY;
}

static inline standby_result_t standby_sample(uint32_t elapsed, bool power_source_valid, bool power,
                                               bool home, bool previous_home)
{
    if (!power_source_valid) return STANDBY_NO_VIN;
    if (power) return STANDBY_POWER;
    if (elapsed == 0 && home) return STANDBY_HOME_HELD;
    if (elapsed >= STANDBY_LIMIT_MS) return STANDBY_TIMEOUT;
    if (home && previous_home) return STANDBY_HOME;
    return STANDBY_WAIT;
}

#endif
