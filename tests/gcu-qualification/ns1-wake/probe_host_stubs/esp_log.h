#ifndef NS1_TEST_ESP_LOG_H
#define NS1_TEST_ESP_LOG_H
#include <stdio.h>
#define ESP_LOGI(tag, fmt, ...) ((void)(tag), (void)printf(fmt, __VA_ARGS__))
#endif
