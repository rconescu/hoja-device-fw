#include "GCUUSBBridge.h"
#include <libusb.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

struct GCUUSBHandle {
    libusb_context *context;
    libusb_device_handle *device;
    int interface_number;
};

static void set_error(char *error, size_t size, const char *message) {
    if (error && size) snprintf(error, size, "%s", message);
}

static int named_gcu(libusb_device_handle *device,
                     const struct libusb_device_descriptor *descriptor) {
    unsigned char manufacturer[64] = {0};
    unsigned char product[64] = {0};
    if (!descriptor->iManufacturer || !descriptor->iProduct) return 0;
    int m = libusb_get_string_descriptor_ascii(device, descriptor->iManufacturer,
                                                manufacturer, sizeof manufacturer);
    int p = libusb_get_string_descriptor_ascii(device, descriptor->iProduct,
                                                product, sizeof product);
    return m == 3 && p == 5 && memcmp(manufacturer, "HHL", 3) == 0 &&
           memcmp(product, "GCU 1", 5) == 0;
}

int gcu_usb_scan_modes(int *normal_count, int *updater_count) {
    if (!normal_count || !updater_count) return -1;
    *normal_count = 0;
    *updater_count = 0;
    libusb_context *context = NULL;
    if (libusb_init(&context) != 0) return -1;
    libusb_device **list = NULL;
    ssize_t count = libusb_get_device_list(context, &list);
    if (count < 0) {
        libusb_exit(context);
        return -1;
    }
    int status = 0;
    for (ssize_t i = 0; i < count; ++i) {
        struct libusb_device_descriptor descriptor;
        if (libusb_get_device_descriptor(list[i], &descriptor) != 0) continue;
        int normal_id = (descriptor.idVendor == 0x057e && descriptor.idProduct == 0x2009) ||
            (descriptor.idVendor == 0x2e8a && (descriptor.idProduct == 0x10dd ||
                                                descriptor.idProduct == 0x10c6));
        int updater_id = descriptor.idVendor == 0x2e8a && descriptor.idProduct == 0x10c6;
        if (!normal_id && !updater_id) continue;
        libusb_device_handle *candidate = NULL;
        if (libusb_open(list[i], &candidate) != 0) {
            status = -1; // Never report absence when a candidate was unreadable.
            continue;
        }
        unsigned char manufacturer[64] = {0};
        unsigned char product[64] = {0};
        int m = descriptor.iManufacturer ?
            libusb_get_string_descriptor_ascii(candidate, descriptor.iManufacturer,
                                                manufacturer, sizeof manufacturer) : -1;
        int p = descriptor.iProduct ?
            libusb_get_string_descriptor_ascii(candidate, descriptor.iProduct,
                                                product, sizeof product) : -1;
        if (normal_id && m == 3 && p == 5 &&
            memcmp(manufacturer, "HHL", 3) == 0 && memcmp(product, "GCU 1", 5) == 0)
            ++*normal_count;
        if (updater_id && m == 16 && p == 12 &&
            memcmp(manufacturer, "Hand Held Legend", 16) == 0 &&
            memcmp(product, "GCU 1 Update", 12) == 0)
            ++*updater_count;
        libusb_close(candidate);
    }
    libusb_free_device_list(list, 1);
    libusb_exit(context);
    return status;
}

static int vendor_interface(libusb_device *device) {
    struct libusb_config_descriptor *config = NULL;
    if (libusb_get_active_config_descriptor(device, &config) != 0) return -1;
    int found = -1;
    for (int i = 0; i < config->bNumInterfaces; i++) {
        const struct libusb_interface *interface = &config->interface[i];
        for (int j = 0; j < interface->num_altsetting; j++) {
            const struct libusb_interface_descriptor *alt = &interface->altsetting[j];
            if (alt->bInterfaceClass != 0xff || alt->bInterfaceSubClass != 0 ||
                alt->bNumEndpoints != 2) continue;
            int in = 0, out = 0;
            for (int k = 0; k < alt->bNumEndpoints; k++) {
                const struct libusb_endpoint_descriptor *ep = &alt->endpoint[k];
                if ((ep->bmAttributes & LIBUSB_TRANSFER_TYPE_MASK) != LIBUSB_TRANSFER_TYPE_BULK)
                    continue;
                in += ep->bEndpointAddress == 0x82;
                out += ep->bEndpointAddress == 0x02;
            }
            if (in == 1 && out == 1) {
                if (found >= 0) { found = -1; goto done; }
                found = alt->bInterfaceNumber;
            }
        }
    }
done:
    libusb_free_config_descriptor(config);
    return found;
}

int gcu_usb_open(GCUUSBHandle **out, char *error, size_t error_size) {
    if (!out) return -1;
    *out = NULL;
    libusb_context *context = NULL;
    if (libusb_init(&context) != 0) {
        set_error(error, error_size, "USB library could not start");
        return -1;
    }
    libusb_device **list = NULL;
    ssize_t count = libusb_get_device_list(context, &list);
    if (count < 0) {
        set_error(error, error_size, "USB devices could not be listed");
        libusb_exit(context);
        return -1;
    }
    libusb_device_handle *selected = NULL;
    int selected_interface = -1;
    int matches = 0;
    for (ssize_t i = 0; i < count; i++) {
        struct libusb_device_descriptor descriptor;
        if (libusb_get_device_descriptor(list[i], &descriptor) != 0) continue;
        if (!((descriptor.idVendor == 0x057e && descriptor.idProduct == 0x2009) ||
              (descriptor.idVendor == 0x2e8a && (descriptor.idProduct == 0x10dd ||
                                                  descriptor.idProduct == 0x10c6)))) continue;
        libusb_device_handle *candidate = NULL;
        if (libusb_open(list[i], &candidate) != 0) continue;
        int interface_number = vendor_interface(list[i]);
        if (named_gcu(candidate, &descriptor) && interface_number >= 0) {
            matches++;
            if (!selected) {
                selected = candidate;
                selected_interface = interface_number;
                continue;
            }
        }
        libusb_close(candidate);
    }
    libusb_free_device_list(list, 1);
    if (matches != 1 || !selected) {
        if (selected) libusb_close(selected);
        libusb_exit(context);
        set_error(error, error_size, matches > 1 ? "Connect only one GCU 1" :
                  "GCU 1 USB configuration interface not found");
        return -1;
    }
    if (libusb_claim_interface(selected, selected_interface) != 0) {
        libusb_close(selected);
        libusb_exit(context);
        set_error(error, error_size, "GCU 1 USB interface is busy; close HHL Gamepad Config");
        return -1;
    }
    GCUUSBHandle *handle = calloc(1, sizeof *handle);
    if (!handle) {
        libusb_release_interface(selected, selected_interface);
        libusb_close(selected);
        libusb_exit(context);
        set_error(error, error_size, "USB memory allocation failed");
        return -1;
    }
    handle->context = context;
    handle->device = selected;
    handle->interface_number = selected_interface;
    *out = handle;
    return 0;
}

void gcu_usb_close(GCUUSBHandle *handle) {
    if (!handle) return;
    libusb_release_interface(handle->device, handle->interface_number);
    libusb_close(handle->device);
    libusb_exit(handle->context);
    free(handle);
}

int gcu_usb_request_allowed(const uint8_t *data, int length) {
    if (!data) return 0;
    if (length == 3 && data[0] == 0xBA &&
        (data[1] == 1 || data[1] == 2) && data[2] == 0)
        return 1; // Optional startup-profile read; edits use a separate gate.
    if (length == 4 && data[0] == 4 && data[1] == 0 &&
        data[2] == 8 && data[3] == 0xFF)
        return 1; // Manufacturer status: transport, mode, sent report rate.
    if (length == 4 && data[0] == 0xB2 && data[1] == 1 &&
        data[2] == 0 && data[3] == 0xFF)
        return 1; // Read-only probe for the separate optional B2 handler.
    if (length == 4 && data[0] == 0xB5 && data[1] >= 1 && data[1] <= 4 &&
        data[2] == 0 && data[3] < 4)
        return 1; // Opt-in face-sequence read only; SET uses a separate command.
    if (length >= 3 && data[0] == 0xB5 && data[1] == 5 &&
        ((length == 3 && data[2] == 2) ||
         (length == 4 && data[2] == 3 && data[3] < 32)))
        return 1; // V5 snapshot metadata/chunks; mutations use a separate gate.
    if (length == 3 && data[0] == 0xB1 && data[1] == 1 &&
        (data[2] < 4 || data[2] == 0xFF || data[2] == 0xFE))
        return 1; // Opt-in saved-host metadata or capture status; no key export.
    if (length == 4 && data[0] == 0xB6 && data[1] == 1 &&
        data[2] < 4)
        return 1; // Opt-in saved-profile snapshot; part FF is metadata.
    if (length == 2 && data[0] == 0xB8 && data[1] <= 2)
        return 1; // Opt-in volatile diagnostic ring; no settings or flash write.
    if (length == 3 && data[0] == 0xB9 && data[1] == 1 && data[2] == 0)
        return 1; // Opt-in GCU V1 LED frame snapshot; no settings or flash write.
    if (length == 3 && data[0] == 0x07 && data[1] == 0 && data[2] < 4)
        return 1; // Manufacturer profile INFO only; no switch/rename/copy.
    if (length == 3 && data[0] == 0x05 && data[1] == 0 &&
        (data[2] == 0xfe || data[2] == 0xff))
        return 1; // Volatile input-report selection; no configuration write.
    if (length == 3 && data[0] == 0x05 && data[1] == 1 && data[2] < 36)
        return 1; // Volatile focus for the raw 12-bit analog input value.
    return length == 2 &&
        ((data[0] == 0x01 && data[1] <= 8) ||
         (data[0] == 0x03 && data[1] <= 7));
}

int gcu_usb_profile_switch_allowed(const uint8_t *data, int length) {
    return data && length == 3 && data[0] == 0x07 && data[1] == 1 && data[2] < 4;
}

int gcu_usb_write_profile_switch(GCUUSBHandle *handle, const uint8_t *data, int length) {
    if (!handle || !gcu_usb_profile_switch_allowed(data, length)) return -1;
    int written = 0;
    int result = libusb_bulk_transfer(handle->device, 0x02, (unsigned char *)data,
                                      length, &written, 750);
    return result == 0 && written == length ? 0 : -1;
}

int gcu_usb_profile_rename_allowed(const uint8_t *data, int length) {
    if (!data || length != 28 || data[0] != 0x07 || data[1] != 2 ||
        data[2] >= 4 || data[3] != 0 || data[4] == 0) return 0;
    int ended = 0;
    for (int i = 4; i < 28; ++i) {
        if (data[i] == 0) ended = 1;
        else if (ended || data[i] < 0x20 || data[i] == 0x7f) return 0;
    }
    return 1;
}

int gcu_usb_write_profile_rename(GCUUSBHandle *handle, const uint8_t *data, int length) {
    if (!handle || !gcu_usb_profile_rename_allowed(data, length)) return -1;
    int written = 0;
    int result = libusb_bulk_transfer(handle->device, 0x02, (unsigned char *)data,
                                      length, &written, 750);
    return result == 0 && written == length ? 0 : -1;
}

int gcu_usb_profile_copy_allowed(const uint8_t *data, int length) {
    return data && length == 4 && data[0] == 0x07 && data[1] == 3 &&
           data[2] < 4 && data[3] < 4 && data[2] != data[3];
}

int gcu_usb_write_profile_copy(GCUUSBHandle *handle, const uint8_t *data, int length) {
    if (!handle || !gcu_usb_profile_copy_allowed(data, length)) return -1;
    int written = 0;
    int result = libusb_bulk_transfer(handle->device, 0x02, (unsigned char *)data,
                                      length, &written, 750);
    return result == 0 && written == length ? 0 : -1;
}

int gcu_usb_profile_restore_allowed(const uint8_t *data, int length) {
    if (!data || length < 8 || data[0] != 0xB7 || data[1] != 1 ||
        data[3] >= 4 || !(data[4] | data[5] | data[6] | data[7])) return 0;
    switch (data[2]) {
    case 0: { // BEGIN: exact record size is checked again by the firmware.
        if (length != 18) return 0;
        int size = data[8] | data[9] << 8;
        return size > 24 && size <= 4096;
    }
    case 1:
        return length >= 11 && length <= 42 && data[9] > 0 &&
               data[9] <= 32 && length == 10 + data[9];
    case 2: // COMMIT, only after the firmware has verified staged CRC.
    case 3: // ABORT, SRAM staging only.
        return length == 8;
    default: return 0;
    }
}

int gcu_usb_write_profile_restore(GCUUSBHandle *handle, const uint8_t *data, int length) {
    if (!handle || !gcu_usb_profile_restore_allowed(data, length)) return -1;
    int written = 0;
    int result = libusb_bulk_transfer(handle->device, 0x02, (unsigned char *)data,
                                      length, &written, 750);
    return result == 0 && written == length ? 0 : -1;
}

int gcu_usb_host_selection_allowed(const uint8_t *data, int length) {
    if (!data || length < 4 || data[0] != 0xB2 || data[1] != 1 || data[2] != 1)
        return 0;
    if (length == 4 && data[3] == 0xFF) return 1; // Automatic selection.
    return length == 10 && data[3] < 4; // Exact saved address guard.
}

int gcu_usb_write_host_selection(GCUUSBHandle *handle, const uint8_t *data, int length) {
    if (!handle || !gcu_usb_host_selection_allowed(data, length)) return -1;
    int written = 0;
    int result = libusb_bulk_transfer(handle->device, 0x02, (unsigned char *)data,
                                      length, &written, 750);
    return result == 0 && written == length ? 0 : -1;
}

int gcu_usb_host_metadata_allowed(const uint8_t *data, int length) {
    if (!data || length < 10 || data[0] != 0xB2 || data[1] != 1 ||
        data[3] >= 4) return 0;
    switch (data[2]) {
    case 2: // Owner classification and matching wake choice.
        return length == 12 && (data[4] == 1 || data[4] == 2) &&
               (data[5] == 0 || data[5] == data[4]);
    case 3: // Existing profile association.
    case 5: // Automatic connection priority.
        return length == 11 && data[4] < 4;
    case 4: // Clear classification, not the pairing bond.
        return length == 10;
    default: return 0;
    }
}

int gcu_usb_write_host_metadata(GCUUSBHandle *handle, const uint8_t *data, int length) {
    if (!handle || !gcu_usb_host_metadata_allowed(data, length)) return -1;
    int written = 0;
    int result = libusb_bulk_transfer(handle->device, 0x02, (unsigned char *)data,
                                      length, &written, 750);
    return result == 0 && written == length ? 0 : -1;
}

int gcu_usb_face_sequence_set_allowed(const uint8_t *data, int length) {
    if (!data || length != 40 || data[0] != 0xB5 ||
        (data[1] < 1 || data[1] > 4) ||
        data[2] != 1 || data[3] < 1 || data[3] > 3 ||
        (data[6] != 0 && !(data[1] >= 2 && data[6] == 2) &&
         !(data[1] >= 3 && data[6] == 3) &&
         !(data[1] == 4 && data[6] == 4)) ||
        data[7] != 0) return 0;
    int trigger = data[4];
    int count = data[5];
    if (count > 8 || (count == 0 ? trigger != 0 || data[6] != 0 :
        (data[6] == 4 ? trigger >= 10 :
         (trigger & ~0x0f) != 0 || __builtin_popcount((unsigned)trigger) !=
         (data[6] == 3 ? 1 : 2)))) return 0;
    int total = 0;
    for (int i = 0; i < 8; i++) {
        int at = 8 + 4 * i;
        int duration = data[at + 2] | data[at + 3] << 8;
        int output = data[at] | data[at + 1] << 8;
        if (i < count) {
            if (data[6] >= 2) {
                if ((output & ~0x0fff) || (output & 0x30) == 0x30 ||
                    (output & 0xc0) == 0xc0) return 0;
            } else if (data[at + 1] || (data[at] & ~0x0f)) return 0;
            if (duration < 20 || duration > 500) return 0;
            total += duration;
        } else if (output || duration) return 0;
    }
    return total <= 2000;
}

int gcu_usb_write_face_sequence(GCUUSBHandle *handle, const uint8_t *data, int length) {
    if (!handle || !gcu_usb_face_sequence_set_allowed(data, length)) return -1;
    int written = 0;
    int result = libusb_bulk_transfer(handle->device, 0x02, (unsigned char *)data,
                                      length, &written, 750);
    return result == 0 && written == length ? 0 : -1;
}

int gcu_usb_face_sequence_v5_write_allowed(const uint8_t *data, int length) {
    if (!data || length < 7 || data[0] != 0xB5 || data[1] != 5 ||
        !(data[3] || data[4] || data[5] || data[6])) return 0;
    if (data[2] == 4) {
        if (length != 19) return 0;
        unsigned old_length = data[7] | (unsigned)data[8] << 8;
        unsigned new_length = data[13] | (unsigned)data[14] << 8;
        return (old_length != 0 || !(data[9] || data[10] || data[11] || data[12])) &&
               (old_length == 0 || old_length == 152 ||
                (old_length >= 156 && old_length <= 1020 &&
                 (old_length - 156) % 108 == 0)) &&
               new_length >= 156 && new_length <= 1020 &&
               (new_length - 156) % 108 == 0;
    }
    if (data[2] == 5) {
        if (length < 10 || length > 41 || data[7] >= 32 ||
            data[8] < 1 || data[8] > 32 || length != 9 + data[8]) return 0;
        return 1;
    }
    return (data[2] == 6 || data[2] == 7) && length == 7;
}

int gcu_usb_write_face_sequence_v5(GCUUSBHandle *handle,
                                   const uint8_t *data, int length) {
    if (!handle || !gcu_usb_face_sequence_v5_write_allowed(data, length)) return -1;
    int written = 0;
    int result = libusb_bulk_transfer(handle->device, 0x02, (unsigned char *)data,
                                      length, &written, 750);
    return result == 0 && written == length ? 0 : -1;
}

int gcu_usb_startup_profiles_set_allowed(const uint8_t *data, int length) {
    if (!data || length != 7 || data[0] != 0xBA ||
        (data[1] != 1 && data[1] != 2) || data[2] != 1)
        return 0;
    const uint8_t mask = data[1] == 1 ? 0xf0 : 0x80;
    return !(data[3] & mask) && !(data[5] & mask) &&
           ((data[3] & 0x10) || !(data[3] & 0x60)) &&
           ((data[5] & 0x10) || !(data[5] & 0x60));
}

int gcu_usb_write_startup_profiles(GCUUSBHandle *handle, const uint8_t *data, int length) {
    if (!handle || !gcu_usb_startup_profiles_set_allowed(data, length)) return -1;
    int written = 0;
    int result = libusb_bulk_transfer(handle->device, 0x02, (unsigned char *)data,
                                      length, &written, 750);
    return result == 0 && written == length ? 0 : -1;
}

int gcu_usb_write(GCUUSBHandle *handle, const uint8_t *data, int length) {
    // Hard read-only gate: no settings, mode, bootloader or flash command.
    if (!handle || !gcu_usb_request_allowed(data, length)) return -1;
    int written = 0;
    int result = libusb_bulk_transfer(handle->device, 0x02, (unsigned char *)data,
                                      length, &written, 750);
    return result == 0 && written == length ? 0 : -1;
}

int gcu_usb_mode_switch_allowed(const uint8_t *data, int length) {
    return data && length == 4 && data[0] == 4 && data[1] == 0 &&
           data[2] == 5 && (data[3] == 0 || data[3] == 6);
}

int gcu_usb_write_mode_switch(GCUUSBHandle *handle, const uint8_t *data, int length) {
    if (!handle || !gcu_usb_mode_switch_allowed(data, length)) return -1;
    int written = 0;
    int result = libusb_bulk_transfer(handle->device, 0x02, (unsigned char *)data,
                                      length, &written, 750);
    return result == 0 && written == length ? 0 : -1;
}

int gcu_usb_settings_request_allowed(const uint8_t *data, int length) {
    static const int block_sizes[9] = {64, 256, 1024, 256, 64, 32, 8, 64, 2048};
    if (!data || length < 4) return 0;
    if (length == 4 && data[0] == 0x04 && data[1] == 0 &&
        data[2] == 0xff && data[3] == 0xff) return 1;
    if (data[0] != 0x02 || data[1] > 8) return 0;
    int count = data[2];
    int part = data[3];
    if (part == 0xff) return count == 0 && length == 4;
    return count > 0 && count <= 32 && length == count + 4 &&
           part * 32 < block_sizes[data[1]] &&
           count <= block_sizes[data[1]] - part * 32;
}

int gcu_usb_write_settings(GCUUSBHandle *handle, const uint8_t *data, int length) {
    if (!handle || !gcu_usb_settings_request_allowed(data, length)) return -1;
    int written = 0;
    int result = libusb_bulk_transfer(handle->device, 0x02, (unsigned char *)data,
                                      length, &written, 750);
    return result == 0 && written == length ? 0 : -1;
}

int gcu_usb_imu_calibration_allowed(const uint8_t *data, int length) {
    return data && length == 4 && data[0] == 0x04 && data[1] == 5 &&
           data[2] == 1 && data[3] == 0xff;
}

int gcu_usb_write_imu_calibration(GCUUSBHandle *handle, const uint8_t *data, int length) {
    if (!handle || !gcu_usb_imu_calibration_allowed(data, length)) return -1;
    int written = 0;
    int result = libusb_bulk_transfer(handle->device, 0x02, (unsigned char *)data,
                                      length, &written, 750);
    return result == 0 && written == length ? 0 : -1;
}

int gcu_usb_haptic_test_allowed(const uint8_t *data, int length) {
    return data && length == 4 && data[0] == 0x04 && data[1] == 6 &&
           data[2] == 1 && data[3] == 0xff;
}

int gcu_usb_write_haptic_test(GCUUSBHandle *handle, const uint8_t *data, int length) {
    if (!handle || !gcu_usb_haptic_test_allowed(data, length)) return -1;
    int written = 0;
    int result = libusb_bulk_transfer(handle->device, 0x02, (unsigned char *)data,
                                      length, &written, 750);
    return result == 0 && written == length ? 0 : -1;
}

int gcu_usb_forget_host_allowed(const uint8_t *data, int length) {
    return data && length == 4 && data[0] == 4 && data[1] == 0 &&
           data[2] == 9 && (data[3] == 0 || data[3] == 6 ||
                            data[3] == 7 || data[3] == 0xFF);
}

int gcu_usb_write_forget_host(GCUUSBHandle *handle, const uint8_t *data, int length) {
    if (!handle || !gcu_usb_forget_host_allowed(data, length)) return -1;
    int written = 0;
    int result = libusb_bulk_transfer(handle->device, 0x02, (unsigned char *)data,
                                      length, &written, 750);
    return result == 0 && written == length ? 0 : -1;
}

int gcu_usb_guided_calibration_allowed(const uint8_t *data, int length) {
    if (!data || length != 4 || data[0] != 4 || data[3] != 0xff) return 0;
    return (data[1] == 2 && (data[2] == 1 || data[2] == 2)) ||
           (data[1] == 1 && (data[2] == 0x7f || data[2] == 0));
}

int gcu_usb_write_guided_calibration(GCUUSBHandle *handle, const uint8_t *data, int length) {
    if (!handle || !gcu_usb_guided_calibration_allowed(data, length)) return -1;
    int written = 0;
    int result = libusb_bulk_transfer(handle->device, 0x02, (unsigned char *)data,
                                      length, &written, 750);
    return result == 0 && written == length ? 0 : -1;
}

int gcu_usb_mapper_reset_allowed(const uint8_t *data, int length) {
    if (!data || length != 4 || data[0] != 4 || data[1] != 8 ||
        data[3] != 0xff) return 0;
    return (data[2] >= 2 && data[2] <= 7) ||
           (data[2] >= 14 && data[2] <= 16);
}

int gcu_usb_write_mapper_reset(GCUUSBHandle *handle, const uint8_t *data, int length) {
    if (!handle || !gcu_usb_mapper_reset_allowed(data, length)) return -1;
    int written = 0;
    int result = libusb_bulk_transfer(handle->device, 0x02, (unsigned char *)data,
                                      length, &written, 750);
    return result == 0 && written == length ? 0 : -1;
}

int gcu_usb_mapper_preview_allowed(const uint8_t *data, int length) {
    if (!data || length != 4 || data[0] != 4 || data[1] != 8 ||
        data[3] != 0xff) return 0;
    return (data[2] >= 8 && data[2] <= 13) ||
           (data[2] >= 17 && data[2] <= 20);
}

int gcu_usb_write_mapper_preview(GCUUSBHandle *handle, const uint8_t *data, int length) {
    if (!handle || !gcu_usb_mapper_preview_allowed(data, length)) return -1;
    int written = 0;
    int result = libusb_bulk_transfer(handle->device, 0x02, (unsigned char *)data,
                                      length, &written, 750);
    return result == 0 && written == length ? 0 : -1;
}

int gcu_usb_read(GCUUSBHandle *handle, uint8_t *data, int capacity, int timeout_ms) {
    if (!handle || !data || capacity < 64 || capacity > 4096 ||
        timeout_ms < 1 || timeout_ms > 1000) return -1;
    int received = 0;
    int result = libusb_bulk_transfer(handle->device, 0x82, data, 64,
                                      &received, (unsigned int)timeout_ms);
    if (result == LIBUSB_ERROR_TIMEOUT) return 0;
    return result == 0 ? received : -1;
}
