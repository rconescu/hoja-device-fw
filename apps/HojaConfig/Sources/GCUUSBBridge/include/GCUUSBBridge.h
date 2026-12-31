#ifndef GCU_USB_BRIDGE_H
#define GCU_USB_BRIDGE_H

#include <stdint.h>
#include <stddef.h>

typedef struct GCUUSBHandle GCUUSBHandle;

// Ordinary reads send 0x01/0x03 blocks, 0x07 profile INFO and volatile
// 0x05 live-input report selection. No settings, flash or profile mutation.
// This transport has no bootloader, firmware or flash API.
int gcu_usb_open(GCUUSBHandle **out, char *error, size_t error_size);
// Descriptor-only presence scan. Opens no interface and sends no firmware or
// settings command. A negative result means the scan was inconclusive.
int gcu_usb_scan_modes(int *normal_count, int *updater_count);
void gcu_usb_close(GCUUSBHandle *handle);
int gcu_usb_request_allowed(const uint8_t *data, int length);
int gcu_usb_write(GCUUSBHandle *handle, const uint8_t *data, int length);
// Volatile manufacturer USB mode change, limited to the two HID modes whose
// GCU 1 vendor interface this client can rediscover. Never changes defaults.
int gcu_usb_mode_switch_allowed(const uint8_t *data, int length);
int gcu_usb_write_mode_switch(GCUUSBHandle *handle, const uint8_t *data, int length);
// Only the guarded settings workflow may call this separate mutation path.
// It accepts manufacturer config block chunks and SAVE_ALL, never firmware,
// pairing commands, bootloader entry or arbitrary vendor messages.
int gcu_usb_settings_request_allowed(const uint8_t *data, int length);
int gcu_usb_write_settings(GCUUSBHandle *handle, const uint8_t *data, int length);
// A separate, exact-command gate for guided IMU calibration. This command
// alters volatile calibration state; SAVE_ALL remains in the settings path.
int gcu_usb_imu_calibration_allowed(const uint8_t *data, int length);
int gcu_usb_write_imu_calibration(GCUUSBHandle *handle, const uint8_t *data, int length);
// Bounded nonpersistent manufacturer motor self-test.
int gcu_usb_haptic_test_allowed(const uint8_t *data, int length);
int gcu_usb_write_haptic_test(GCUUSBHandle *handle, const uint8_t *data, int length);
// Exact manufacturer forget-host command: Switch, Steam or Wii only.
int gcu_usb_forget_host_allowed(const uint8_t *data, int length);
int gcu_usb_write_forget_host(GCUUSBHandle *handle, const uint8_t *data, int length);
// Exact start/finish commands for guided stick and trigger calibration.
int gcu_usb_guided_calibration_allowed(const uint8_t *data, int length);
int gcu_usb_write_guided_calibration(GCUUSBHandle *handle, const uint8_t *data, int length);
// Exact manufacturer per-mode mapper defaults. Never permits DEFAULT_ALL or
// arbitrary commands; higher layers require a private backup and readback.
int gcu_usb_mapper_reset_allowed(const uint8_t *data, int length);
int gcu_usb_write_mapper_reset(GCUUSBHandle *handle, const uint8_t *data, int length);
// Temporary mapper preview commands only; no reset, block write or SAVE_ALL.
int gcu_usb_mapper_preview_allowed(const uint8_t *data, int length);
int gcu_usb_write_mapper_preview(GCUUSBHandle *handle, const uint8_t *data, int length);
// Manufacturer's exact existing PROFILE SWITCH, isolated from the read gate.
int gcu_usb_profile_switch_allowed(const uint8_t *data, int length);
int gcu_usb_write_profile_switch(GCUUSBHandle *handle, const uint8_t *data, int length);
// Exact manufacturer PROFILE RENAME, kept separate from INFO and SWITCH.
int gcu_usb_profile_rename_allowed(const uint8_t *data, int length);
int gcu_usb_write_profile_rename(GCUUSBHandle *handle, const uint8_t *data, int length);
// Exact manufacturer PROFILE COPY. Higher layers require a backed-up active
// destination; this transport gate only constrains packet shape.
int gcu_usb_profile_copy_allowed(const uint8_t *data, int length);
int gcu_usb_write_profile_copy(GCUUSBHandle *handle, const uint8_t *data, int length);
// Opt-in inactive saved-profile restore. Application layer performs the
// device-bound backup, active-slot, stale-record and readback checks.
int gcu_usb_profile_restore_allowed(const uint8_t *data, int length);
int gcu_usb_write_profile_restore(GCUUSBHandle *handle, const uint8_t *data, int length);
// Guarded optional saved-host selection only; no bond or wake-policy changes.
int gcu_usb_host_selection_allowed(const uint8_t *data, int length);
int gcu_usb_write_host_selection(GCUUSBHandle *handle, const uint8_t *data, int length);
// Optional B2 saved-host metadata edits (classification, profile, priority).
// No bond erasure, pairing key access, or unguarded slot operations.
int gcu_usb_host_metadata_allowed(const uint8_t *data, int length);
int gcu_usb_write_host_metadata(GCUUSBHandle *handle, const uint8_t *data, int length);
// Optional B5 face-sequence record. Never exposed through the read-only gate;
// caller must verify private backups, device state and durable readback.
int gcu_usb_face_sequence_set_allowed(const uint8_t *data, int length);
int gcu_usb_write_face_sequence(GCUUSBHandle *handle, const uint8_t *data, int length);
// B5/V5 whole-record transaction framing only. The Swift workflow checks
// device binding, record policy, stale data and durable post-commit readback.
int gcu_usb_face_sequence_v5_write_allowed(const uint8_t *data, int length);
int gcu_usb_write_face_sequence_v5(GCUUSBHandle *handle, const uint8_t *data, int length);
// Versioned optional startup-profile shortcut edit, outside the read-only gate.
int gcu_usb_startup_profiles_set_allowed(const uint8_t *data, int length);
int gcu_usb_write_startup_profiles(GCUUSBHandle *handle, const uint8_t *data, int length);
int gcu_usb_read(GCUUSBHandle *handle, uint8_t *data, int capacity, int timeout_ms);

#endif
