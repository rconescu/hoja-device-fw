#include "board_config.h"
#include "hardware/sync.h"
#include "pico/stdlib.h"

int main(void)
{
    // SW16 grounds ESP32 GPIO0. Hold it while this program releases ESP_EN.
    // ESP_EN is shared with the CH340 reset circuit and is only driven low.
    gpio_init(BLUETOOTH_DRIVER_ENABLE_PIN);
    gpio_put(BLUETOOTH_DRIVER_ENABLE_PIN, false);
    gpio_set_dir(BLUETOOTH_DRIVER_ENABLE_PIN, GPIO_OUT);

    gpio_init(USB_MUX_DRIVER_ENABLE_PIN);
    gpio_put(USB_MUX_DRIVER_ENABLE_PIN, true);
    gpio_set_dir(USB_MUX_DRIVER_ENABLE_PIN, GPIO_OUT);
    sleep_ms(20);

    gpio_init(USB_MUX_DRIVER_SELECT_PIN);
    gpio_put(USB_MUX_DRIVER_SELECT_PIN, true);
    gpio_set_dir(USB_MUX_DRIVER_SELECT_PIN, GPIO_OUT);
    sleep_ms(20);
    gpio_put(USB_MUX_DRIVER_ENABLE_PIN, false);

    sleep_ms(100);
    gpio_set_dir(BLUETOOTH_DRIVER_ENABLE_PIN, GPIO_IN);

    // RP2040 reset releases the mux to its board defaults.
    for (;;)
        __wfi();
}
