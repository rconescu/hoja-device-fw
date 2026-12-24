#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>
#include "esp_bt.h"
#include "esp_random.h"
#include "freertos/FreeRTOS.h"
#include "freertos/queue.h"
#include "freertos/task.h"
#include "nvs_flash.h"

enum {
    HCI_RESET = 0x0c03,
    HCI_READ_VERSION = 0x1001,
    HCI_LE_CREATE_CONNECTION = 0x200d,
    HCI_LE_CREATE_CONNECTION_CANCEL = 0x200e,
    HCI_LE_CLEAR_FILTER_ACCEPT_LIST = 0x2010,
    HCI_LE_ADD_TO_FILTER_ACCEPT_LIST = 0x2011,
    HCI_SUCCESS = 0,
    HCI_INVALID_PARAMETERS = 0x12,
};

typedef struct {
    uint8_t status;
    uint16_t opcode;
    uint8_t hci_version;
    uint16_t hci_revision;
} command_result_t;

static QueueHandle_t results;

static uint16_t read_le16(const uint8_t *bytes)
{
    return bytes[0] | (uint16_t)bytes[1] << 8;
}

static void controller_ready(void) {}

static int receive_event(uint8_t *data, uint16_t size)
{
    if (size < 7 || data[0] != 4 || size != data[2] + 3)
        return 0;

    command_result_t event = {0};
    if (data[1] == 0x0e) {
        event.opcode = read_le16(data + 4);
        event.status = data[6];
        if (event.opcode == HCI_READ_VERSION && event.status == 0 && size == 15) {
            event.hci_version = data[7];
            event.hci_revision = read_le16(data + 8);
        }
    } else if (data[1] == 0x0f) {
        event.opcode = read_le16(data + 5);
        event.status = data[3];
    } else {
        return 0;
    }
    xQueueSend(results, &event, 0);
    return 0;
}

static const esp_vhci_host_callback_t callback = {controller_ready, receive_event};

static int command(uint16_t opcode, const uint8_t *params, uint8_t length)
{
    uint8_t packet[29] = {1, opcode & 0xff, opcode >> 8, length};
    if (length > sizeof(packet) - 4)
        return -1;
    if (length)
        memcpy(packet + 4, params, length);

    TickType_t start = xTaskGetTickCount();
    TickType_t limit = pdMS_TO_TICKS(1000);
    while (!esp_vhci_host_check_send_available()) {
        if (xTaskGetTickCount() - start >= limit)
            return -1;
        vTaskDelay(1);
    }
    esp_vhci_host_send_packet(packet, length + 4);

    TickType_t elapsed;
    while ((elapsed = xTaskGetTickCount() - start) < limit) {
        command_result_t event;
        if (!xQueueReceive(results, &event, limit - elapsed))
            return -1;
        if (event.opcode != opcode)
            continue;
        if (opcode == HCI_READ_VERSION && event.status == HCI_SUCCESS)
            printf("GCU-INTERVAL hci_version=%u hci_revision=%u\n", event.hci_version, event.hci_revision);
        return event.status;
    }
    return -1;
}

static bool prepare_peer(void)
{
    // Nobody is assigned this random address. The volatile controller list
    // restricts the initiator to this one destination, and accepts no other peer.
    uint8_t peer[7] = {1};
    esp_fill_random(peer + 1, 6);
    peer[6] = (peer[6] & 0x3f) | 0xc0;
    return command(HCI_LE_CLEAR_FILTER_ACCEPT_LIST, NULL, 0) == HCI_SUCCESS &&
           command(HCI_LE_ADD_TO_FILTER_ACCEPT_LIST, peer, sizeof(peer)) == HCI_SUCCESS;
}

static int probe_interval(uint8_t units)
{
    uint8_t request[25] = {
        [0] = 16, [2] = 16, [4] = 1, [5] = 1,
        [13] = units, [15] = units, [19] = 200,
    };
    int status = command(HCI_LE_CREATE_CONNECTION, request, sizeof(request));
    printf("GCU-INTERVAL initiator_us=%u status=%d\n", (unsigned)units * 1250, status);
    if (status == HCI_SUCCESS) {
        int cancel = command(HCI_LE_CREATE_CONNECTION_CANCEL, NULL, 0);
        printf("GCU-INTERVAL cancel_status=%d\n", cancel);
        if (cancel != HCI_SUCCESS)
            return -1;
    }
    if (command(HCI_RESET, NULL, 0) != HCI_SUCCESS || !prepare_peer())
        return -1;
    return status;
}

void app_main(void)
{
    esp_bt_controller_config_t config = BT_CONTROLLER_INIT_CONFIG_DEFAULT();
    if (nvs_flash_init() != ESP_OK) {
        puts("GCU-INTERVAL startup failed");
        return;
    }
    if (esp_bt_controller_mem_release(ESP_BT_MODE_CLASSIC_BT) != ESP_OK) {
        puts("GCU-INTERVAL unable to release unused Classic memory");
        return;
    }
    if (esp_bt_controller_init(&config) != ESP_OK ||
        esp_bt_controller_enable(config.mode) != ESP_OK) {
        puts("GCU-INTERVAL controller initialization failed");
        return;
    }
    results = xQueueCreate(8, sizeof(command_result_t));
    if (esp_vhci_host_register_callback(&callback) != ESP_OK ||
        command(HCI_RESET, NULL, 0) != HCI_SUCCESS ||
        command(HCI_READ_VERSION, NULL, 0) != HCI_SUCCESS || !prepare_peer()) {
        puts("GCU-INTERVAL control commands failed");
        return;
    }

    int first = probe_interval(12);
    int nominal_minimum = probe_interval(6);
    int short_interval = probe_interval(4);
    int last = probe_interval(12);
    bool valid = first == HCI_SUCCESS && nominal_minimum == HCI_SUCCESS && last == HCI_SUCCESS &&
                 (short_interval == HCI_SUCCESS || short_interval == HCI_INVALID_PARAMETERS);
    printf("GCU-INTERVAL controller_mode=%u qualification=%s\n", config.mode, valid ? "valid" : "inconclusive");
}
