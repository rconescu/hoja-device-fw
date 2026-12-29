#include <assert.h>
#include <setjmp.h>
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

#define main diagnostic_main
#include "../../../recovery/ram-startup-watchdog/main.c"
#undef main

static struct gcu_test_watchdog_hw registers;
struct gcu_test_watchdog_hw *watchdog_hw = &registers;
static jmp_buf stop;
static unsigned enabled;

void watchdog_enable(uint32_t delay_ms, bool pause_on_debug)
{
    assert(delay_ms == 1500u && !pause_on_debug);
    assert(registers.scratch[0] == BOOT_REQUEST_UPDATE);
    assert(registers.scratch[1] == ~BOOT_REQUEST_UPDATE);
    enabled++;
}

void tight_loop_contents(void)
{
    longjmp(stop, 1);
}

int main(void)
{
    if (!setjmp(stop))
        (void)diagnostic_main();
    assert(enabled == 1);
    assert(boot_request_take(BOOT_REQUEST_UPDATE));
    assert(!boot_request_take(BOOT_REQUEST_UPDATE));
    puts("PASS SRAM helper arms updater request and allows watchdog expiry");
    return 0;
}
