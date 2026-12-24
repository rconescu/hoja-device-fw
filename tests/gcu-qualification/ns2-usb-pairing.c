#include <assert.h>
#include <stdbool.h>
#include <stdint.h>
#include <string.h>

#include "ns2_lib.h"

static ns2_pairing_s saved;
static unsigned saves;

void ns2_api_hook_set_pairing(const ns2_pairing_s *pairing)
{
    saved = *pairing;
    saves++;
}

static uint16_t command(uint8_t sub, const uint8_t *data, uint16_t len, uint8_t reply[NS2_USB_COMMAND_REPLY_MAX])
{
    uint8_t request[64] = {0x15, 0x91, 0x00, sub};
    assert(len <= sizeof(request) - 8);
    if (len)
        memcpy(request + 8, data, len);
    uint16_t n = ns2_usb_process_command(request, (uint16_t)(8 + len), reply, NS2_USB_COMMAND_REPLY_MAX);
    assert(n == 0 || (reply[0] == 0x15 && reply[1] == 1 && reply[3] == sub));
    return n;
}

int main(void)
{
    const uint8_t own_mac[6] = {2, 4, 6, 8, 10, 12};
    const uint8_t host_mac[6] = {14, 16, 18, 20, 22, 24};
    const uint8_t address[] = {0, 1, 24, 22, 20, 18, 16, 14};
    const uint8_t exchange[] = {0, 1, 3, 5, 7, 9, 11, 13, 15, 17, 19, 21, 23, 25, 27, 29, 31};
    const uint8_t challenge[] = {0, 2, 4, 6, 8, 10, 12, 14, 16, 18, 20, 22, 24, 26, 28, 30, 32};
    const uint8_t finish[] = {0};
    uint8_t reply[NS2_USB_COMMAND_REPLY_MAX] = {0};

    ns2_device_config_s cfg = {0};
    cfg.type = NS2_DEVTYPE_GC;
    cfg.transport = NS2_TRANSPORT_USB;
    cfg.usb_pairing = NS2_USB_PAIRING_DECLINE;
    memcpy(cfg.device_mac, own_mac, 6);
    memcpy(cfg.device_serial, "HJW50000000012", 14);
    assert(ns2_api_init(&cfg) == NS2_CONFIG_OK);
    assert(command(1, address, sizeof(address), reply) == 8);
    assert(saves == 0);
    uint8_t adv[NS2_ADV_DATA_MAX_SIZE] = {0};
    assert(ns2_api_get_advertisement(adv, true) == 31 && adv[16] == 0);

    cfg.usb_pairing = NS2_USB_PAIRING_NORMAL;
    assert(ns2_api_init(&cfg) == NS2_CONFIG_OK);
    assert(command(1, address, sizeof(address), reply) == 17);
    assert(reply[8] == 1 && reply[9] == 4 && reply[10] == 1);
    for (unsigned i = 0; i < 6; i++)
        assert(reply[11 + i] == own_mac[5 - i]);

    assert(command(4, exchange, sizeof(exchange), reply) == 25);
    assert(reply[8] == 1);
    uint8_t expected_key[16];
    for (unsigned i = 0; i < 16; i++)
        expected_key[15 - i] = exchange[1 + i] ^ reply[9 + i];

    assert(command(2, challenge, sizeof(challenge), reply) == 25);
    assert(reply[8] == 1);
    assert(command(3, finish, sizeof(finish), reply) == 9);
    assert(saves == 1);
    assert(memcmp(saved.host_mac, host_mac, 6) == 0);
    assert(memcmp(saved.ltk, expected_key, 16) == 0);

    // A reinitialization can restore the synthetic bond, and its wake advert targets that host.
    cfg.transport = NS2_TRANSPORT_BLE;
    memcpy(cfg.host_mac, saved.host_mac, 6);
    assert(ns2_api_init(&cfg) == NS2_CONFIG_OK);
    ns2_api_set_ltk(saved.ltk);
    assert(ns2_api_get_advertisement(adv, true) == 31 && adv[16] == 0x81);
    for (unsigned i = 0; i < 6; i++)
        assert(adv[17 + i] == host_mac[5 - i]);
    assert(ns2_api_is_paired());
    return 0;
}
