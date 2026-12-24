#include <stddef.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>

#include "hardware/watchdog.h"
#include "hardware/flash.h"
#include "pico/bootrom.h"
#include "pico/stdlib.h"
#include "tusb.h"
#include "hhl_tusb.h"
#include "ns2_lib.h"
#include "identity.h"
#include "main.h"

#define FLASH_BYTES      0x100000u
#define PAIRING_TIME_MS  240000u

#if GCU_NS2_DEBUG_ROM
#define TRACE_WORD (*(volatile uint32_t *)0x20020000u)
#define TRACE(v) (TRACE_WORD = (v))
#else
#define TRACE(v) ((void)0)
#endif

static ns2_pairing_s captured;
static uint8_t own_mac[6];
static char serial[17];
static bool paired;
static bool quit_requested;
static uint32_t quit_at_ms;
static uint8_t pairing_commands;
static uint8_t reply_failures;
static uint8_t pairing_stages;

void ns2_api_hook_set_pairing(const ns2_pairing_s *pairing)
{
    captured = *pairing;
    paired = true;
}

void ns2_api_hook_get_input(ns2_input_s *input)
{
    memset(input, 0, sizeof(*input));
    input->ls_x = input->ls_y = input->rs_x = input->rs_y = 2048;
    gpio_put(PGPIO_SCAN_B, false);
    sleep_us(15);
    input->a = !gpio_get(PGPIO_PUSH_G);
    gpio_put(PGPIO_SCAN_B, true);
    gpio_put(PGPIO_SCAN_C, false);
    sleep_us(15);
    input->home = !gpio_get(PGPIO_PUSH_I);
    gpio_put(PGPIO_SCAN_C, true);
}

static int16_t vendor_request(uint8_t request, uint16_t value, uint8_t *out, uint16_t cap)
{
    if (request == 0x7Eu)
    {
        // Mac-only readout: marker, paired, own MAC, host MAC, key, command/reply counts.
        if (cap < 36)
            return -1;
        memset(out, 0, 36);
        memcpy(out, "GCU2", 4);
        out[4] = paired ? 1 : 0;
        memcpy(out + 5, own_mac, 6);
        if (paired)
        {
            memcpy(out + 11, captured.host_mac, 6);
            memcpy(out + 17, captured.ltk, 16);
        }
        out[33] = pairing_commands;
        out[34] = reply_failures;
        out[35] = pairing_stages; // Address, key, confirmation, finalisation seen.
        return 36;
    }
    if (request == 0x7Fu)
    {
        quit_requested = true;
        quit_at_ms = to_ms_since_boot(get_absolute_time()) + 300u;
        return 0;
    }
    return ns2_usb_vendor_request(request, value, out, cap);
}

static void command_rx(const uint8_t *data, uint16_t len)
{
    uint8_t reply[NS2_USB_COMMAND_REPLY_MAX];
    bool pairing = len >= 4 && data[0] == 0x15;
    if (pairing)
    {
        if (pairing_commands != 255)
            pairing_commands++;
        switch (data[3])
        {
        case 0x01: pairing_stages |= 0x01; break;
        case 0x04: pairing_stages |= 0x02; break;
        case 0x02: pairing_stages |= 0x04; break;
        case 0x03: pairing_stages |= 0x08; break;
        default: break;
        }
    }
    uint16_t n = ns2_usb_process_command(data, len, reply, sizeof(reply));
    if (pairing && !n && reply_failures != 255)
        reply_failures++;
    if (n && !hhl_tusb_ns2_reply(reply, n) && reply_failures != 255)
        reply_failures++;
}

int main(void)
{
    watchdog_enable(3000, false);
    TRACE(1); // entered SRAM application
    gpio_init(PGPIO_SCAN_B);
    gpio_put(PGPIO_SCAN_B, true);
    gpio_set_dir(PGPIO_SCAN_B, GPIO_OUT);
    gpio_init(PGPIO_SCAN_C);
    gpio_put(PGPIO_SCAN_C, true);
    gpio_set_dir(PGPIO_SCAN_C, GPIO_OUT);
    gpio_init(PGPIO_PUSH_G);
    gpio_pull_up(PGPIO_PUSH_G);
    gpio_init(PGPIO_PUSH_I);
    gpio_pull_up(PGPIO_PUSH_I);
    // BOOTSEL loaded this no-flash image without boot2. Restore the read-only XIP path before
    // consulting the installed settings; flash_start_xip performs no erase or program command.
    flash_start_xip();
    if (!gcu_ram_ns2_identity((const uint8_t *)XIP_BASE, FLASH_BYTES, own_mac))
        goto done;
    TRACE(2); // own identity read from a validated settings record

    ns2_device_config_s cfg = {0};
    cfg.type = NS2_DEVTYPE_GC;
    cfg.transport = NS2_TRANSPORT_USB;
    cfg.usb_pairing = NS2_USB_PAIRING_NORMAL;
    memcpy(cfg.device_mac, own_mac, 6);
    uint32_t id = ((uint32_t)own_mac[2] << 24) | ((uint32_t)own_mac[3] << 16) |
                  ((uint32_t)own_mac[4] << 8) | own_mac[5];
    snprintf(serial, sizeof(serial), "HJW5%010lu", (unsigned long)id);
    memcpy(cfg.device_serial, serial, 16);
    memset(&cfg.colors, 0xFF, sizeof(cfg.colors));
    if (ns2_api_init(&cfg) != NS2_CONFIG_OK)
        goto done;
    TRACE(3); // protocol accepted own identity

    hhl_tusb_config_s usb = {0};
    usb.driver = HHL_TUSB_DRIVER_NS2;
    usb.strings.manufacturer = "Hand Held Legend";
    usb.strings.product = "GameCube Controller";
    usb.strings.serial_number = serial;
    ns2_usb_get_descriptor_params(&usb.ns2.device_descriptor, &usb.ns2.config_descriptor,
        &usb.ns2.config_descriptor_len, &usb.ns2.report_descriptor,
        &usb.ns2.report_descriptor_len);
    usb.ns2.vendor_request = vendor_request;
    usb.ns2.command_rx = command_rx;
    usb.ns2.reset = ns2_usb_reset;
    hhl_tusb_init(&usb);
    TRACE(4); // USB class configured
    if (!hhl_tusb_start())
        goto done;
    TRACE(5); // TinyUSB started

    uint32_t started = to_ms_since_boot(get_absolute_time());
    uint32_t next_report = started;
    while (to_ms_since_boot(get_absolute_time()) - started < PAIRING_TIME_MS)
    {
        hhl_tusb_task();
        uint32_t now = to_ms_since_boot(get_absolute_time());
#if GCU_NS2_DEBUG_ROM
        if (tud_mounted())
            TRACE(7); // Mac completed USB configuration
        else if (now - started >= 8000u)
        {
            TRACE(6); // TinyUSB started, but USB never mounted
            break;
        }
#endif
        if (quit_requested && (int32_t)(now - quit_at_ms) >= 0)
            break;
        if ((int32_t)(now - next_report) >= 0)
        {
            next_report = now + 4;
            if (hhl_tusb_report_ready())
            {
                uint8_t input[64];
                uint16_t len = 0;
                if (ns2_usb_generate_inputreport(input, &len) && len > 1)
                    hhl_tusb_report_send(input[0], input + 1, len - 1);
            }
        }
        watchdog_update();
        tight_loop_contents();
    }
    hhl_tusb_stop();
done:
#if GCU_NS2_DEBUG_ROM
    watchdog_disable();
    reset_usb_boot(0, 0);
#endif
    sleep_ms(100);
    watchdog_reboot(0, 0, 0);
    while (true) tight_loop_contents();
}
