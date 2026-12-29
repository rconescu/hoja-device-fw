#include <assert.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>

#define PICO_RP2040 1
#define PICO_FLASH_SIZE_BYTES 0x100000u
#define HOJA_BOOT_FLASH_SIZE_BYTES 0x100000u
#define HOJA_BOOT_SIZE 0x8000u
#define HOJA_BOOT_RADIO_SIZE 0u
#define HOJA_BOOT_TOP_SIZE 0x10000u
#define HOJA_BOOT_STAGE_HEADER_SIZE 0x1000u

#include "hal/rp2040/startup_guard.h"

static struct gcu_test_watchdog_hw registers;
struct gcu_test_watchdog_hw *watchdog_hw = &registers;

static void reset_state(rp2040_startup_guard_s *guard)
{
    for (unsigned i = 0; i < 8; i++)
        registers.scratch[i] = 0;
    __atomic_store_n(&guard->armed, 0u, __ATOMIC_RELEASE);
}

int main(void)
{
    rp2040_startup_guard_s guard;

    // If startup never reaches the scheduler, the watchdog reset hands the
    // existing HUPD request to the loader exactly once.
    reset_state(&guard);
    registers.scratch[2] = 0xFA017000u; // loader fault record
    registers.scratch[5] = 0x12345678u; // HOJA boot memory
    rp2040_startup_guard_arm(&guard);
    assert(guard.armed);
    assert(registers.scratch[0] == BOOT_REQUEST_UPDATE);
    assert(registers.scratch[1] == ~BOOT_REQUEST_UPDATE);
    assert(!rp2040_startup_guard_feed_allowed(&guard));
    assert(boot_request_take(BOOT_REQUEST_UPDATE));
    assert(!boot_request_take(BOOT_REQUEST_UPDATE));
    assert(registers.scratch[2] == 0xFA017000u);
    assert(registers.scratch[5] == 0x12345678u);

    // A healthy first task pass or intentional normal restart clears only
    // this guard's request.
    reset_state(&guard);
    rp2040_startup_guard_arm(&guard);
    rp2040_startup_guard_ack(&guard);
    rp2040_startup_guard_ack(&guard);
    assert(!guard.armed);
    assert(rp2040_startup_guard_feed_allowed(&guard));
    assert(!boot_request_take(BOOT_REQUEST_UPDATE));

    reset_state(&guard);
    rp2040_startup_guard_arm(&guard);
    rp2040_startup_guard_ack(&guard); // ordinary sys_hal_reboot()
    assert(!boot_request_take(BOOT_REQUEST_UPDATE));

    // A separate configuration-beacon request survives a normal reboot.
    reset_state(&guard);
    rp2040_startup_guard_arm(&guard);
    boot_request_set(BOOT_REQUEST_BEACON);
    rp2040_startup_guard_ack(&guard);
    assert(boot_request_take(BOOT_REQUEST_BEACON));

    // Deliberate entry bypasses normal-reboot acknowledgement.
    reset_state(&guard);
    rp2040_startup_guard_arm(&guard);
    rp2040_startup_guard_update(&guard);
    assert(!guard.armed);
    assert(boot_request_take(BOOT_REQUEST_UPDATE));

    puts("PASS startup guard request, acknowledgement, reboot and beacon isolation");
    return 0;
}
