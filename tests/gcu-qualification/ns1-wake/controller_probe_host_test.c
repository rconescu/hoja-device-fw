#ifdef NDEBUG
#undef NDEBUG
#endif
#include <assert.h>
#include <stdint.h>
#include <string.h>

#include "esp32_controller_probe.h"
#include "esp_chip_info.h"

static _Alignas(8) uint8_t function_table[0x2c0];
static bool enabled;
static bool mapped = true;

void * volatile ld_csb_rx_env;
void * volatile ld_csb_tx_env;
void * volatile r_ip_funcs_p;

void r_hci_bt_acl_bdaddr_register_hack(void) {}
void r_lc_start_hack(void) {}

int esp_bt_controller_get_status(void) { return enabled ? 1 : 0; }
void esp_chip_info(esp_chip_info_t *info) { info->revision = 31; }
bool esp_ptr_in_dram(const void *address)
{
    const uintptr_t value = (uintptr_t)address;
    const uintptr_t first = (uintptr_t)function_table;
    return mapped && value >= first && value < first + sizeof(function_table);
}

static void set_hook(unsigned offset, uintptr_t hook)
{
    const uint32_t address = (uint32_t)hook;
    memcpy(function_table + offset, &address, sizeof(address));
}

int main(void)
{
    ns1_controller_probe_result_t result = {0};
    assert(!ns1_controller_probe(NULL));
    r_ip_funcs_p = function_table;
    set_hook(0x174, (uintptr_t)&r_hci_bt_acl_bdaddr_register_hack);
    set_hook(0x2b4, (uintptr_t)&r_lc_start_hack);
    assert(ns1_controller_probe(&result));
    assert(result.chip_revision == 31 && !result.controller_enabled);
    assert(!result.function_table_in_dram && !result.hci_register_hook_installed);

    enabled = true;
    assert(ns1_controller_probe(&result));
    assert(result.controller_enabled && result.csb_rx_idle && result.csb_tx_idle);
    assert(result.function_table_in_dram && result.hci_register_hook_installed &&
           result.lc_start_hook_installed);

    set_hook(0x174, 0);
    assert(ns1_controller_probe(&result));
    assert(!result.hci_register_hook_installed && result.lc_start_hook_installed);
    set_hook(0x174, (uintptr_t)&r_hci_bt_acl_bdaddr_register_hack);
    set_hook(0x2b4, 0);
    assert(ns1_controller_probe(&result));
    assert(result.hci_register_hook_installed && !result.lc_start_hook_installed);
    set_hook(0x2b4, (uintptr_t)&r_lc_start_hack);

    mapped = false;
    assert(ns1_controller_probe(&result));
    assert(!result.function_table_in_dram && !result.hci_register_hook_installed &&
           !result.lc_start_hook_installed);
    mapped = true;
    r_ip_funcs_p = function_table + 1;
    assert(ns1_controller_probe(&result) && !result.function_table_in_dram);
    r_ip_funcs_p = function_table + 16;
    assert(ns1_controller_probe(&result) && !result.function_table_in_dram);

    r_ip_funcs_p = function_table;
    ld_csb_rx_env = function_table;
    assert(ns1_controller_probe(&result) && !result.csb_rx_idle && result.csb_tx_idle);
    return 0;
}
