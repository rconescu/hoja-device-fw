#include "esp32_controller_probe.h"

#include <stddef.h>
#include <stdint.h>
#include <string.h>

#include "esp_bt.h"
#include "esp_chip_info.h"
#include "esp_log.h"
#include "esp_memory_utils.h"

// These are archive-provided functions, never called by this diagnostic.
extern void r_hci_bt_acl_bdaddr_register_hack(void);
extern void r_lc_start_hack(void);

// Independently checked against config_hci_funcs_reset and
// config_lc_funcs_reset in the pinned ESP-IDF controller archive.
enum { HCI_REGISTER_HOOK_OFFSET = 0x174, LC_START_HOOK_OFFSET = 0x2b4 };
#if !defined(GCU_NS1_PROBE_HOST_TEST)
_Static_assert(sizeof(void *) == 4, "ESP32 function-table offsets require 32-bit pointers");
#endif

// ESP-IDF v5.5.7 esp32.rom.ld resolves the two CSB environment cells. The
// linked controller archive overrides its ROM-map r_ip_funcs_p PROVIDE with
// a BSS pointer cell; the build script checks this distinction in the map.
// Reading these values after controller initialization does not call ROM code
// or modify state. Recheck the map and chip revision for any other build.
extern void * volatile ld_csb_rx_env;
extern void * volatile ld_csb_tx_env;
extern void * volatile r_ip_funcs_p;

bool ns1_controller_probe(ns1_controller_probe_result_t *result)
{
    if (!result)
        return false;

    *result = (ns1_controller_probe_result_t){0};
    esp_chip_info_t info = {0};
    esp_chip_info(&info);
    result->chip_revision = (uint16_t)info.revision;
    result->controller_enabled =
        esp_bt_controller_get_status() == ESP_BT_CONTROLLER_STATUS_ENABLED;
    if (!result->controller_enabled)
        return true; // Controller data cells have no useful live interpretation.

    result->csb_rx_idle = ld_csb_rx_env == NULL;
    result->csb_tx_idle = ld_csb_tx_env == NULL;
    const uintptr_t table = (uintptr_t)r_ip_funcs_p;
    result->function_table_in_dram = table != 0 &&
        (table & (sizeof(uint32_t) - 1u)) == 0 &&
        table <= UINTPTR_MAX - LC_START_HOOK_OFFSET - sizeof(uint32_t) &&
        esp_ptr_in_dram((const void *)table) &&
        esp_ptr_in_dram((const void *)(table + LC_START_HOOK_OFFSET + sizeof(uint32_t) - 1u));
    if (result->function_table_in_dram) {
        uint32_t hci_hook = 0;
        uint32_t lc_hook = 0;
        memcpy(&hci_hook, (const void *)(table + HCI_REGISTER_HOOK_OFFSET), sizeof(hci_hook));
        memcpy(&lc_hook, (const void *)(table + LC_START_HOOK_OFFSET), sizeof(lc_hook));
        result->hci_register_hook_installed =
            hci_hook == (uint32_t)(uintptr_t)&r_hci_bt_acl_bdaddr_register_hack;
        result->lc_start_hook_installed =
            lc_hook == (uint32_t)(uintptr_t)&r_lc_start_hack;
    }
    return true;
}

void ns1_controller_probe_log(void)
{
    ns1_controller_probe_result_t result = {0};
    if (!ns1_controller_probe(&result))
        return;
    ESP_LOGI("ns1_state", "rev=%u enabled=%u rx_idle=%u tx_idle=%u table_dram=%u hci_hook=%u lc_hook=%u",
             (unsigned)result.chip_revision, (unsigned)result.controller_enabled,
             (unsigned)result.csb_rx_idle, (unsigned)result.csb_tx_idle,
             (unsigned)result.function_table_in_dram,
             (unsigned)result.hci_register_hook_installed,
             (unsigned)result.lc_start_hook_installed);
}
