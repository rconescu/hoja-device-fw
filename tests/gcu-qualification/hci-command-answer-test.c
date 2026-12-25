#include <assert.h>
#include <stdint.h>
#include <stdio.h>

#include "drivers/bluetooth/esp32_hci_command.h"

int main(void)
{
    const uint16_t waiting = 0x1003;
    const uint8_t complete[] = {0x0e, 0x04, 0x01, 0x03, 0x10, 0x00};
    const uint8_t status[] = {0x0f, 0x04, 0x00, 0x01, 0x03, 0x10};
    const uint8_t unrelated[] = {0x0e, 0x04, 0x01, 0x02, 0x10, 0x00};
    const uint8_t malformed_status[] = {0x0f, 0x03, 0x00, 0x01, 0x03, 0x10};
    const uint8_t short_complete[] = {0x0e, 0x04, 0x01, 0x03, 0x10};
    const uint8_t event[] = {0x3e, 0x04, 0x01, 0x03, 0x10, 0x00};

    assert(esp32_hci_command_answered(complete, sizeof complete, waiting));
    assert(esp32_hci_command_answered(status, sizeof status, waiting));
    assert(!esp32_hci_command_answered(unrelated, sizeof unrelated, waiting));
    assert(!esp32_hci_command_answered(malformed_status, sizeof malformed_status, waiting));
    assert(!esp32_hci_command_answered(short_complete, sizeof short_complete, waiting));
    assert(!esp32_hci_command_answered(event, sizeof event, waiting));
    assert(!esp32_hci_command_answered(NULL, 0, waiting));

    // Validate every truncation of both response shapes before reading an opcode.
    for (size_t n = 0; n < sizeof complete; ++n)
        assert(!esp32_hci_command_answered(complete, (uint16_t)n, waiting));
    for (size_t n = 0; n < sizeof status; ++n)
        assert(!esp32_hci_command_answered(status, (uint16_t)n, waiting));

    puts("PASS ESP32 HCI watchdog answers only the pending opcode");
    return 0;
}
