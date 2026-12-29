#ifndef TEST_HOJA_H
#define TEST_HOJA_H
#include "drivers/battery/bq25180.h"
typedef struct { bq25180_cfg_s battery; } hoja_config_s;
const hoja_config_s *hoja_config_get(void);
#endif
