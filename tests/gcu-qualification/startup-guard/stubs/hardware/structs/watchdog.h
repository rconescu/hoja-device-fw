#ifndef GCU_TEST_WATCHDOG_H
#define GCU_TEST_WATCHDOG_H

#include <stdint.h>
typedef volatile uint32_t io_rw_32;
extern struct gcu_test_watchdog_hw
{
    io_rw_32 scratch[8];
} *watchdog_hw;

#endif
