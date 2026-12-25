#ifdef NDEBUG
#undef NDEBUG
#endif
#include <assert.h>
#include <stdint.h>
#include <string.h>

#include "classic_caps.h"

int main(void)
{
    uint8_t commands[64] = {0};
    gcu_classic_commands_s cmd = {.csb_receive = true};
    assert(!gcu_classic_parse_commands(commands, 63, &cmd) && cmd.csb_receive);
    assert(!gcu_classic_parse_commands(NULL, 64, &cmd));
    assert(!gcu_classic_parse_commands(commands, 64, NULL));
    commands[30] = 0xc0;
    commands[31] = 0x0f;
    assert(gcu_classic_parse_commands(commands, 64, &cmd));
    assert(cmd.truncated_page && cmd.truncated_page_cancel &&
           cmd.csb_transmit && cmd.csb_receive &&
           cmd.start_sync_train && cmd.receive_sync_train);
    memset(commands, 0, sizeof(commands));
    commands[29] = 0xff; // Neighboring octets do not claim these capabilities.
    assert(gcu_classic_parse_commands(commands, 64, &cmd));
    assert(!cmd.truncated_page && !cmd.truncated_page_cancel &&
           !cmd.csb_transmit && !cmd.csb_receive &&
           !cmd.start_sync_train && !cmd.receive_sync_train);

    uint8_t page[10] = {2, 2, 0x0f};
    gcu_classic_page2_s ext = {0};
    assert(gcu_classic_parse_page2(page, sizeof(page), &ext));
    assert(ext.csb_master && ext.csb_slave && ext.sync_train_master && ext.sync_scan_slave);
    page[0] = 0;
    assert(!gcu_classic_parse_page2(page, sizeof(page), &ext));
    page[0] = 2;
    page[1] = 1;
    assert(!gcu_classic_parse_page2(page, sizeof(page), &ext));
    page[1] = 2;
    assert(!gcu_classic_parse_page2(page, sizeof(page) - 1, &ext));
    assert(!gcu_classic_parse_page2(NULL, sizeof(page), &ext));
    assert(!gcu_classic_parse_page2(page, sizeof(page), NULL));
    assert(ext.csb_master); // Invalid responses never overwrite the output.
    return 0;
}
