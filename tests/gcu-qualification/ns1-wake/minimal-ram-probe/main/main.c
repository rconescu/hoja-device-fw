#include <stdint.h>
#include <stdio.h>

#include "esp_bt.h"
#include "esp_chip_info.h"
#include "esp_memory_utils.h"

extern void * volatile ld_csb_rx_env;
extern void * volatile ld_csb_tx_env;
extern void * volatile r_ip_funcs_p;

void app_main(void)
{
    esp_chip_info_t info = {0};
    esp_chip_info(&info);
    const esp_bt_controller_config_t config = BT_CONTROLLER_INIT_CONFIG_DEFAULT();
    const esp_err_t init = esp_bt_controller_init(&config);
    const esp_err_t enabled = init == ESP_OK ? esp_bt_controller_enable(ESP_BT_MODE_BTDM) : init;
    const uintptr_t table = (uintptr_t)r_ip_funcs_p;
    printf("GCU_NS1_RAM_PROBE rev=%u init=%d enable=%d rx_idle=%u tx_idle=%u table_dram=%u\n",
           (unsigned)info.revision, (int)init, (int)enabled,
           ld_csb_rx_env == NULL, ld_csb_tx_env == NULL,
           table != 0 && esp_ptr_in_dram((const void *)table));
    if (enabled == ESP_OK)
        (void)esp_bt_controller_disable();
    if (init == ESP_OK)
        (void)esp_bt_controller_deinit();
}
