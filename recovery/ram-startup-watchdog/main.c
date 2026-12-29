#include "hal/rp2040/boot_layout.h"
#include "hardware/watchdog.h"
#include "pico/stdlib.h"

// Volatile SRAM diagnostic only. The installed application must first enter
// immutable BOOTSEL through its closed-case USB command. Copying this no_flash
// UF2 runs this code from RAM and leaves every flash sector untouched. The
// diagnostic requests the HOJA USB updater and lets the watchdog EXPIRE,
// unlike the ordinary application path that calls watchdog_reboot().
int main(void)
{
    boot_request_set(BOOT_REQUEST_UPDATE);
    watchdog_enable(1500, false);
    for (;;)
        tight_loop_contents();
}
