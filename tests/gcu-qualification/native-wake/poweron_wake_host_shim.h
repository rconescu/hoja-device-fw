#ifndef GCU_POWERON_WAKE_HOST_SHIM_H
#define GCU_POWERON_WAKE_HOST_SHIM_H

#include <stdbool.h>
#include <stdint.h>

typedef int i2c_inst_t;
extern i2c_inst_t *i2c1;
enum {
    BLUETOOTH_DRIVER_ENABLE_PIN = 26,
    GPIO_OUT = 1,
    GPIO_IN = 0,
    CORE_REPORTFORMAT_SWPRO = 1,
    CORE_REPORTFORMAT_SLIPPI = 2,
    GAMEPAD_TRANSPORT_BLUETOOTH = 3,
    RADIO_PROBE_BATTERY = 4,
};
typedef struct {
    int reportformat, transport;
    bool mode_chosen, pairing;
    unsigned flags;
} boot_info_s;
typedef struct { bool connected, plugged; } battery_status_s;
typedef struct { uint8_t host_mac_switch[6]; } gamepadConfig_s;
extern gamepadConfig_s *gamepad_config;
typedef struct { uint8_t link_key[16]; } switchpairConfig_s;
extern switchpairConfig_s *switchpair_config;
typedef struct { uint8_t selected; } console_hosts_s;
bool console_hosts_load(console_hosts_s *out);
bool console_hosts_legacy_wake_allowed(const console_hosts_s *hosts,
                                       const uint8_t legacy_mac[6], const uint8_t legacy_key[16],
                                       const uint8_t active_mac[6], const uint8_t active_key[16]);
typedef struct {
    bool power_interrupted, radio_identity_matches;
    int radio_start_status;
    int advertising_parameters_status;
    int advertising_data_status;
    int advertising_enable_status;
} radio_wake_result_t;

const boot_info_s *boot_get_info(void);
void battery_get_status(battery_status_s *);
bool battery_init_complete(void);
bool battery_peek_status(battery_status_s *);
bool transport_bt_host_paired(int);
void transport_mode_mac(uint8_t[6], int);
bool ns2_pairing_store_load(const uint8_t[6], uint8_t[6], uint8_t[16]);
uint32_t i2c_init(i2c_inst_t *, uint32_t);
int i2c_write_timeout_us(i2c_inst_t *, uint8_t, const uint8_t *, unsigned, bool, unsigned);
int i2c_read_timeout_us(i2c_inst_t *, uint8_t, uint8_t *, unsigned, bool, unsigned);
void gpio_put(unsigned, bool);
void gpio_set_dir(unsigned, unsigned);
void sleep_ms(unsigned);
void watchdog_update(void);
uint16_t radio_probe(i2c_inst_t *, uint8_t, bool (*)(void), int);
bool radio_probe_ns2_wake(i2c_inst_t *, uint8_t, bool (*)(void),
                          const uint8_t[6], const uint8_t[6], radio_wake_result_t *);
unsigned esp32_battery_percent(uint16_t);

#if defined(GCU_POWERON_WAKE_EARLY_RGB) && GCU_POWERON_WAKE_EARLY_RGB
#define RGB_TASK_INTERVAL 11111u
#define COLOR_WHITE 1
#define COLOR_YELLOW 2
uint32_t time_us_32(void);
void mapper_init(void);
void rgb_init(int mode, int brightness);
void rgb_task(uint64_t timestamp);
void rgb_set_pulsing(int color);
void rgb_clear_pulsing(void);
void gcu_poweron_wake_rgb_tick(void);
void gcu_poweron_wake_advertising_started(void);
#endif

#endif
