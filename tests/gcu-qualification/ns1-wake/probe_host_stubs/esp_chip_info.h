#ifndef NS1_TEST_ESP_CHIP_INFO_H
#define NS1_TEST_ESP_CHIP_INFO_H
typedef struct { int revision; } esp_chip_info_t;
void esp_chip_info(esp_chip_info_t *info);
#endif
