#ifndef NATIVE_WAKE_HOST_SHIM_H
#define NATIVE_WAKE_HOST_SHIM_H
#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

enum {
    PGPIO_BUTTON_MODE = 5, PGPIO_SCAN_C = 16, PGPIO_PUSH_I = 10,
    BLUETOOTH_DRIVER_ENABLE_PIN = 26, GPIO_FUNC_I2C = 3,
    GPIO_IN = 0, GPIO_OUT = 1, CORE_REPORTFORMAT_SLIPPI = 2,
    CORE_REPORTFORMAT_SWPRO = 0, GAMEPAD_METHOD_BLUETOOTH = 2,
    RADIO_PROBE_BATTERY = 0, clk_adc = 0, clk_rtc = 1,
};
typedef int i2c_inst_t;
extern i2c_inst_t *i2c1;
typedef uint32_t absolute_time_t;
typedef struct {
    uint8_t report_format, gamepad_method, mode_chosen;
} boot_memory_s;
typedef struct {
    bool power_interrupted;
    bool radio_identity_matches;
} radio_wake_result_t;
typedef struct { uint8_t host_mac_switch[6]; } gamepadConfig_s;
typedef struct { uint8_t link_key[16]; } switchpairConfig_s;
typedef struct { uint8_t selected; } console_hosts_s;
extern gamepadConfig_s *gamepad_config;
extern switchpairConfig_s *switchpair_config;
bool console_hosts_load(console_hosts_s *out);
bool console_hosts_legacy_wake_allowed(const console_hosts_s *hosts,
                                       const uint8_t legacy_mac[6], const uint8_t legacy_key[16],
                                       const uint8_t active_mac[6], const uint8_t active_key[16]);

void i2c_init(i2c_inst_t *, uint32_t);
void gpio_set_function(unsigned, unsigned);
void gpio_set_dir(unsigned, unsigned);
void gpio_put(unsigned, bool);
bool gpio_get(unsigned);
int i2c_write_timeout_us(i2c_inst_t *, uint8_t, const uint8_t *, size_t, bool, uint32_t);
int i2c_read_timeout_us(i2c_inst_t *, uint8_t, uint8_t *, size_t, bool, uint32_t);
void sleep_ms(unsigned);
void watchdog_update(void);
void set_sys_clock_48mhz(void);
void clock_stop(unsigned);
absolute_time_t make_timeout_time_ms(unsigned);
bool time_reached(absolute_time_t);
void transport_mode_mac(uint8_t out[6], unsigned);
bool ns2_pairing_store_load(const uint8_t[6], uint8_t[6], uint8_t[16]);
bool transport_bt_take_native_wake_request(void);
unsigned esp32_battery_percent(uint16_t);
uint16_t radio_probe(i2c_inst_t *, uint8_t, bool (*)(void), unsigned);
bool radio_probe_ns2_wake(i2c_inst_t *, uint8_t, bool (*)(void),
                          const uint8_t[6], const uint8_t[6], radio_wake_result_t *);
void boot_set_memory(boot_memory_s *);
void sys_hal_reboot(void);
void tight_loop_contents(void);
#endif
