#ifndef GCU_TEST_HARDWARE_FLASH_H
#define GCU_TEST_HARDWARE_FLASH_H
#define FLASH_SECTOR_SIZE 4096u
#define FLASH_PAGE_SIZE 256u
#define PICO_FLASH_SIZE_BYTES 1048576u
#include <stdint.h>
extern uint8_t virtual_flash[PICO_FLASH_SIZE_BYTES];
#define XIP_BASE ((uintptr_t)virtual_flash)
#endif
