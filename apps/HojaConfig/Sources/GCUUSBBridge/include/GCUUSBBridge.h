#ifndef GCU_USB_BRIDGE_H
#define GCU_USB_BRIDGE_H

#include <stdint.h>
#include <stddef.h>

typedef struct GCUUSBHandle GCUUSBHandle;

// Read-only users send only 0x01 and 0x03 manufacturer block requests.
// This transport has no bootloader, firmware or flash API.
int gcu_usb_open(GCUUSBHandle **out, char *error, size_t error_size);
void gcu_usb_close(GCUUSBHandle *handle);
int gcu_usb_request_allowed(const uint8_t *data, int length);
int gcu_usb_write(GCUUSBHandle *handle, const uint8_t *data, int length);
int gcu_usb_read(GCUUSBHandle *handle, uint8_t *data, int capacity, int timeout_ms);

#endif
