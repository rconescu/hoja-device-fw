#include <stdint.h>
#include <stdio.h>

#include "hardware/watchdog.h"
#include "pico/stdio_usb.h"
#include "pico/stdlib.h"

// ROM-to-ROM debug handoff. The preceding SRAM diagnostic writes this word outside its own
// image. This helper reads it, prints only the stage number, and returns to installed firmware.
int main(void)
{
    watchdog_enable(3000, false);
    uint32_t stage = *(volatile const uint32_t *)0x20020000u;
    stdio_init_all();
    uint32_t started = to_ms_since_boot(get_absolute_time());
    while (!stdio_usb_connected() && to_ms_since_boot(get_absolute_time()) - started < 5000u)
    {
        watchdog_update();
        sleep_ms(20);
    }
    if (stdio_usb_connected())
    {
        printf("GCU-NS2-STAGE %lu\n", (unsigned long)stage);
        stdio_flush();
        sleep_ms(400);
    }
    watchdog_reboot(0, 0, 0);
    while (true) tight_loop_contents();
}
