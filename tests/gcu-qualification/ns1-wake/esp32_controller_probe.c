#include "esp32_controller_probe.h"

#include <stddef.h>
#include <stdint.h>

#include "esp_bt.h"
#include "esp_chip_info.h"
#include "esp_log.h"
#include "esp_memory_utils.h"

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
    const void *table = r_ip_funcs_p;
    result->function_table_in_dram = table != NULL &&
        ((uintptr_t)table & (sizeof(void *) - 1u)) == 0 && esp_ptr_in_dram(table);
    return true;
}

void ns1_controller_probe_log(void)
{
    ns1_controller_probe_result_t result = {0};
    if (!ns1_controller_probe(&result))
        return;
    ESP_LOGI("ns1_state", "rev=%u enabled=%u rx_idle=%u tx_idle=%u table_dram=%u",
             (unsigned)result.chip_revision, (unsigned)result.controller_enabled,
             (unsigned)result.csb_rx_idle, (unsigned)result.csb_tx_idle,
             (unsigned)result.function_table_in_dram);
}
