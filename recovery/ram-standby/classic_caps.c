#include "classic_caps.h"

bool gcu_classic_parse_commands(const uint8_t *data, size_t size,
                                 gcu_classic_commands_s *out)
{
    if (!data || !out || size != 64)
        return false;
    const gcu_classic_commands_s result = {
        .truncated_page = (data[30] & (1u << 6)) != 0,
        .truncated_page_cancel = (data[30] & (1u << 7)) != 0,
        .csb_transmit = (data[31] & (1u << 0)) != 0,
        .csb_receive = (data[31] & (1u << 1)) != 0,
        .start_sync_train = (data[31] & (1u << 2)) != 0,
        .receive_sync_train = (data[31] & (1u << 3)) != 0,
    };
    *out = result;
    return true;
}

bool gcu_classic_parse_page2(const uint8_t *data, size_t size,
                              gcu_classic_page2_s *out)
{
    if (!data || !out || size != 10 || data[0] != 2 || data[1] < 2)
        return false;
    const gcu_classic_page2_s result = {
        .csb_master = (data[2] & (1u << 0)) != 0,
        .csb_slave = (data[2] & (1u << 1)) != 0,
        .sync_train_master = (data[2] & (1u << 2)) != 0,
        .sync_scan_slave = (data[2] & (1u << 3)) != 0,
    };
    *out = result;
    return true;
}
