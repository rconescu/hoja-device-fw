#ifndef GCU_TEST_WATCHDOG_API_H
#define GCU_TEST_WATCHDOG_API_H

#include <stdbool.h>
#include <stdint.h>
void watchdog_enable(uint32_t delay_ms, bool pause_on_debug);

#endif
