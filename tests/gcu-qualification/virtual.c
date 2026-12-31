/* USB and flash boundaries for a stateful host build of the firmware settings handlers. */
#include <assert.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#if defined(GCU_VIRTUAL_MAPPER_BENCH) && GCU_VIRTUAL_MAPPER_BENCH
#include <time.h>
#if defined(__APPLE__)
#include <mach/mach_time.h>
#endif
#endif
#if defined(HOJA_GCU_R4K_HOST_PROFILE) && HOJA_GCU_R4K_HOST_PROFILE
#include <pthread.h>
#endif

#include "hardware/flash.h"
#include "hoja.h"
#include "input/imu.h"
#include "input/mapper.h"
#include "input/hover.h"
#if defined(GCU_VIRTUAL_MAPPER_BENCH) && GCU_VIRTUAL_MAPPER_BENCH
#include "input/face_automation_policy.h"
#include "transport/transport.h"
#endif
#include "usb/webusb.h"
#include "utilities/settings.h"
#include "utilities/profiles.h"
#include "utilities/console_hosts.h"
#include "hal/record_hal.h"
#include "utilities/boot.h"
#if defined(HOJA_GCU_R4K_RGB_RULES) && HOJA_GCU_R4K_RGB_RULES
#include "devices/animations/rgb_rules.h"
#endif
#if defined(HOJA_GCU_R4K_TURBO) && HOJA_GCU_R4K_TURBO
#include "input/turbo_runtime.h"
#endif
#if defined(HOJA_GCU_R4K_FACE_SEQUENCE) && HOJA_GCU_R4K_FACE_SEQUENCE
#include "input/face_sequence_runtime.h"
#endif

uint8_t virtual_flash[PICO_FLASH_SIZE_BYTES];
static const char *flash_path;
static int write_limit = -1;
static unsigned writes;
static uint8_t legacy_page[FLASH_SECTOR_SIZE];
static core_params_s core_params = {.transport_type = GAMEPAD_TRANSPORT_USB};
static uint16_t left_trigger, right_trigger;
static uint16_t sticks[4] = {2048, 2048, 2048, 2048};
static uint64_t simulated_time;
static bool imu_read_fails;
static bool virtual_game_hold;
static unsigned virtual_forgets;
static boot_memory_s virtual_boot_memory;
static unsigned virtual_reboots;
static unsigned virtual_hoja_bootloader;
static unsigned virtual_rom_bootloader;
static bool virtual_plugged = true;
#if defined(HOJA_GCU_R4K_PROGRAMMING_MODE) && HOJA_GCU_R4K_PROGRAMMING_MODE
const boot_info_s *boot_get_info(void)
{
    static const boot_info_s normal = {0};
    return &normal;
}
#endif
static bool virtual_remote_send(const uint8_t *data, uint16_t size)
{
    (void)data;
    (void)size;
    return true;
}
static const webusb_sink_s virtual_remote_sink = {.send = virtual_remote_send};
extern uint8_t _calibration_ch_active;

#if defined(HOJA_GCU_R4K_HOST_PROFILE) && HOJA_GCU_R4K_HOST_PROFILE
static void *profile_queue_stress(void *unused)
{
    (void)unused;
    for (unsigned i = 0; i < 20000; ++i)
    {
        profiles_queue_host_profile((uint8_t)(i % PROFILES_COUNT));
        assert(profiles_host_handoff_state() <= PROFILES_HOST_HANDOFF_FAILED);
        if ((i & 3u) == 0)
            profiles_cancel_host_profile();
    }
    return NULL;
}
#endif

static deviceInfoStatic_s device = {
    .name = "GCU 1", .maker = "HHL", .fw_version = 1798031577,
    .manifest_url = "https://raw.githubusercontent.com/HandHeldLegend/hoja-device-fw/main/builds/gcu_1/manifest.json",
    .firmware_url = "https://raw.githubusercontent.com/HandHeldLegend/hoja-device-fw/main/builds/gcu_1/gcu_1.uf2",
};
static bluetoothInfoStatic_s radio = {
    .part_number = "ESP32 HCI", .external_update_supported = 1, .external_version_number = 0xb005,
    .bluetooth_bdr_supported = 1, .bluetooth_ble_supported = 1,
};
inputInfoStatic_s input_static;
analogInfoStatic_s analog_static = {.axis_lx = 1, .axis_ly = 1, .axis_rx = 1, .axis_ry = 1};
static hapticInfoStatic_s haptic;
static imuInfoStatic_s imu;
static batteryInfoStatic_s battery;
static rgbInfoStatic_s rgb;

static void save_flash(uint32_t offset)
{
    FILE *file = fopen(flash_path, "r+b");
    if (file)
    {
        assert(fseek(file, offset, SEEK_SET) == 0);
        assert(fwrite(virtual_flash + offset, 1, FLASH_SECTOR_SIZE, file) == FLASH_SECTOR_SIZE);
    }
    else
    {
        file = fopen(flash_path, "wb");
        assert(file);
        assert(fwrite(virtual_flash, 1, sizeof(virtual_flash), file) == sizeof(virtual_flash));
    }
    assert(fclose(file) == 0);
}

bool flash_hal_write_sector(uint32_t offset, const uint8_t *data, uint32_t len, uint32_t lockout)
{
    assert(lockout && offset % FLASH_SECTOR_SIZE == 0 && len == FLASH_SECTOR_SIZE);
    assert(offset <= sizeof(virtual_flash) - len);
    memset(virtual_flash + offset, 0xff, len);
    size_t programmed = write_limit >= 0 && (uint32_t)write_limit < len ? (uint32_t)write_limit : len;
    memcpy(virtual_flash + offset, data, programmed);
    ++writes;
    save_flash(offset);
    return programmed == len;
}

bool flash_hal_read(uint8_t *data, uint32_t size, uint32_t page)
{
    assert(page == 0 && size <= sizeof(legacy_page));
    memcpy(data, legacy_page, size);
    return true;
}

bool flash_hal_write(uint8_t *data, uint32_t size, uint32_t page)
{
    assert(page == 0 && size <= sizeof(legacy_page));
    memcpy(legacy_page, data, size);
    return true;
}

bool hhl_tusb_webusb_report_send(const uint8_t *data, uint16_t size)
{
    assert(size <= 64);
    for (uint16_t i = 0; i < size; i++)
        printf("%02x", data[i]);
    putchar('\n');
    return true;
}

bool static_config_block_bytes(static_block_t block, uint8_t **data, uint32_t *size)
{
    struct { void *data; uint32_t size; } blocks[] = {
        {&device, sizeof(device)}, {&input_static, sizeof(input_static)},
        {&analog_static, sizeof(analog_static)}, {&haptic, sizeof(haptic)}, {&imu, sizeof(imu)},
        {&battery, sizeof(battery)}, {&radio, sizeof(radio)}, {&rgb, sizeof(rgb)},
    };
    if ((unsigned)block >= sizeof(blocks) / sizeof(blocks[0])) return false;
    *data = blocks[block].data;
    *size = blocks[block].size;
    return true;
}

void static_config_read_block_ctx(static_block_t block, setting_callback_ctx_t callback,
                                  void *context)
{
    uint8_t *bytes;
    uint32_t size;
    if (!static_config_block_bytes(block, &bytes, &size)) return;
    for (uint32_t offset = 0; offset < size; offset += 32)
    {
        uint8_t packet[36] = {WEBUSB_ID_READ_STATIC_BLOCK, block,
            (uint8_t)(size - offset < 32 ? size - offset : 32), (uint8_t)(offset / 32)};
        memcpy(packet + 4, bytes + offset, packet[2]);
        callback(packet, packet[2] + 4, context);
    }
    uint8_t done[] = {WEBUSB_ID_READ_STATIC_BLOCK, block, 0, 255};
    callback(done, sizeof(done), context);
}

static void static_legacy_callback(const uint8_t *data, uint16_t size,
                                   void *context)
{
    setting_callback_t callback = *(setting_callback_t *)context;
    callback(data, size);
}

void static_config_read_block(static_block_t block, setting_callback_t callback)
{
    static_config_read_block_ctx(block, static_legacy_callback, &callback);
}

void cb_hoja_read_joystick(uint16_t *out) { memcpy(out, sticks, sizeof(sticks)); }
uint8_t imu_driver_channel_count(void) { return 2; }
bool imu_driver_read(uint8_t channel, imu_data_s *out)
{
    *out = (imu_data_s){.gx = 12 + channel, .gy = -7, .gz = 4, .az = 4096};
    return !imu_read_fails;
}
void rgb_clear_pulsing(void) {}
void sys_hal_sleep_ms(uint32_t ms) { simulated_time += (uint64_t)ms * 1000; }
void rgb_set_pulsing(rgb_s color) { (void)color; }

void cb_hoja_read_input(mapper_input_s *input)
{
    input->inputs[INPUT_CODE_LT_ANALOG] = left_trigger;
    input->inputs[INPUT_CODE_RT_ANALOG] = right_trigger;
}

bool hhl_tusb_webusb_report_ready_blocking(int timeout) { (void)timeout; return true; }
#if defined(GCU_VIRTUAL_MAPPER) && GCU_VIRTUAL_MAPPER
static hoja_config_s virtual_hoja_config;
const hoja_config_s *hoja_config_get(void) { return &virtual_hoja_config; }
#if defined(GCU_VIRTUAL_MAPPER_BENCH) && GCU_VIRTUAL_MAPPER_BENCH
void pcm_play_bump(bool right, bool left) { (void)right; (void)left; }
bool face_automation_supported(core_reportformat_t format)
{
    return format == CORE_REPORTFORMAT_SWPRO;
}
transport_connection_status_t transport_current_connection(void)
{
    return TP_CONNSTAT_CONNECTED;
}
#endif
#else
void mapper_app_heard(void) {}
void mapper_webusb_remap_preview_end(void) {}
void mapper_hold_game_inputs(bool hold) { virtual_game_hold = hold; }
bool mapper_game_inputs_held(void) { return virtual_game_hold; }
void mapper_init(void) {}
#endif
bool haptics_init(void) { return true; }
void rgb_init(int mode, int brightness) { (void)mode; (void)brightness; }
void anm_authentic_refresh(void) {}
uint32_t sys_hal_core_num(void) { return 1; }
uint32_t sys_hal_irq_save(void) { return 0; }
void sys_hal_irq_restore(uint32_t state) { (void)state; }
uint32_t sys_hal_random(void) { return 0x42; }
uint64_t sys_hal_now_us(void) { return simulated_time; }
void sys_hal_reboot(void) { ++virtual_reboots; }
void sys_hal_bootloader(void) { ++virtual_hoja_bootloader; }
void sys_hal_rom_bootloader(void) { ++virtual_rom_bootloader; }
void boot_set_memory(boot_memory_s *memory) { virtual_boot_memory = *memory; }
bool hoja_request_usb_mode(core_reportformat_t format) { (void)format; return false; }
bool transport_dongle_forget(void) { return false; }
bool transport_bt_forget_host(core_reportformat_t format)
{
    (void)format;
    ++virtual_forgets;
    return false;
}
void battery_get_status(battery_status_s *status)
{
    *status = (battery_status_s){.plugged = virtual_plugged};
}
core_params_s *core_current_params(void) { return &core_params; }
core_reportformat_t core_current_reportformat(void) { return CORE_REPORTFORMAT_SWPRO; }
uint32_t tasks_sent_count(void) { return 0; }
void macro_tourney_set(bool enabled) { (void)enabled; }
bool macro_tourney_check(void) { return false; }
#if !defined(GCU_VIRTUAL_MAPPER) || !GCU_VIRTUAL_MAPPER
void mapper_config_command(mapper_cmd_t cmd, webreport_cmd_confirm_t cb) { cb(CFG_BLOCK_INPUT, cmd, false, NULL, 0); }
void mapper_config_command_session(mapper_cmd_t cmd, webreport_cmd_confirm_t cb,
                                   webusb_session_s session)
{
    if (webusb_session_current(session)) mapper_config_command(cmd, cb);
}
#endif
void haptic_config_cmd(haptic_cmd_t cmd, webreport_cmd_confirm_t cb) { cb(CFG_BLOCK_HAPTIC, cmd, false, NULL, 0); }
void haptic_config_cmd_session(haptic_cmd_t cmd, webreport_cmd_confirm_t cb,
                               webusb_session_s session)
{
    if (webusb_session_current(session)) haptic_config_cmd(cmd, cb);
}

static void packet(char *line)
{
    size_t length = strcspn(line, "\n");
    assert(length <= 128 && length % 2 == 0);
    uint8_t bytes[64];
    for (size_t i = 0; i < length / 2; i++)
    {
        unsigned value;
        assert(sscanf(line + 2 * i, "%2x", &value) == 1);
        bytes[i] = value;
    }
    webusb_command_handler(bytes, length / 2);
}

#if defined(GCU_VIRTUAL_MAPPER_BENCH) && GCU_VIRTUAL_MAPPER_BENCH
enum { MAPPED_BENCH_SAMPLES = 16384, MAPPED_BENCH_WARMUP = 2048 };
static uint64_t mapped_samples[MAPPED_BENCH_SAMPLES];
static volatile uint32_t mapped_sink;

static uint64_t bench_now_ns(void)
{
#if defined(__APPLE__)
    static mach_timebase_info_data_t scale;
    if (!scale.denom)
        assert(mach_timebase_info(&scale) == KERN_SUCCESS);
    return mach_absolute_time() * scale.numer / scale.denom;
#else
    struct timespec time;
    assert(clock_gettime(CLOCK_MONOTONIC, &time) == 0);
    return (uint64_t)time.tv_sec * 1000000000u + (uint64_t)time.tv_nsec;
#endif
}

static int bench_compare(const void *left, const void *right)
{
    const uint64_t a = *(const uint64_t *)left;
    const uint64_t b = *(const uint64_t *)right;
    return (a > b) - (a < b);
}

static void bench_mapped_input(void)
{
    // Acquisition stays outside the timed region: this measures the real
    // mapper's snapshot/read, mapping and optional automation work only.
    mapper_config_command_session(MAPPER_CMD_DEFAULT_SWITCH,
                                  webusb_command_confirm_cb,
                                  webusb_session_capture());
    mapper_init();
    bool saw_axis = false;
    for (unsigned i = 0; i < MAPPED_BENCH_WARMUP + MAPPED_BENCH_SAMPLES; ++i) {
        simulated_time += 1000u;
        left_trigger = (i & 64u) ? 3500u : 0u;
        right_trigger = (i & 128u) ? 2800u : 0u;
        sticks[0] = (i & 64u) ? 900u : 2048u;
        hover_task(simulated_time);
        analog_task(simulated_time);
        const uint64_t start = bench_now_ns();
        const mapper_input_s mapped = mapper_get_input();
        const uint64_t elapsed = bench_now_ns() - start;
        mapped_sink += mapped.inputs[SWITCH_CODE_A] +
                       mapped.inputs[SWITCH_CODE_LX_LEFT];
        saw_axis |= mapped.inputs[SWITCH_CODE_LX_LEFT] != 0u;
        if (i >= MAPPED_BENCH_WARMUP)
            mapped_samples[i - MAPPED_BENCH_WARMUP] = elapsed;
    }
    assert(saw_axis); // A neutral-only benchmark would hide input work.
    qsort(mapped_samples, MAPPED_BENCH_SAMPLES, sizeof(mapped_samples[0]),
          bench_compare);
    printf("mapped_host_ns min=%llu median=%llu p95=%llu p99=%llu max=%llu "
           "samples=%u sink=%u\n",
           (unsigned long long)mapped_samples[0],
           (unsigned long long)mapped_samples[MAPPED_BENCH_SAMPLES / 2],
           (unsigned long long)mapped_samples[MAPPED_BENCH_SAMPLES * 95 / 100],
           (unsigned long long)mapped_samples[MAPPED_BENCH_SAMPLES * 99 / 100],
           (unsigned long long)mapped_samples[MAPPED_BENCH_SAMPLES - 1],
           MAPPED_BENCH_SAMPLES, mapped_sink);
}
#endif

int main(int argc, char **argv)
{
    assert(argc == 2);
    setvbuf(stdout, NULL, _IOLBF, 0);
    flash_path = argv[1];
    memset(virtual_flash, 0xff, sizeof(virtual_flash));
    FILE *file = fopen(flash_path, "rb");
    if (file)
    {
        assert(fread(virtual_flash, 1, sizeof(virtual_flash), file) == sizeof(virtual_flash));
        fclose(file);
    }

    settings_live_s factory = {0};
    gamepadConfig_s *old = (void *)factory.gamepad_configuration_block;
    old->gamepad_config_version = CFG_BLOCK_GAMEPAD_VERSION;
    old->gamepad_default_mode = CORE_REPORTFORMAT_SINPUT;
    old->gamepad_mac_address[0] = 2;
#if defined(GCU_VIRTUAL_DISCONNECT_TIMEOUT) && GCU_VIRTUAL_DISCONNECT_TIMEOUT
    const uint8_t policy[11] = {'G', 'I', 'D', '2', 44, 1, 211, 254, 10, 245, 0};
    memcpy(old->reserved, policy, sizeof(policy));
#endif
    imuConfig_s *legacy_imu = (void *)factory.imu_configuration_block;
    legacy_imu->imu_config_version = 0x13;
    legacy_imu->imu_gyro_sensitivity[0] = 120;
    legacy_imu->imu_gyro_sensitivity[1] = 150;
    legacy_imu->imu_gyro_sensitivity[2] = 110;
    memcpy(legacy_page, &factory, sizeof(factory));
    input_static.input_info[INPUT_CODE_LT_ANALOG].input_type = MAPPER_INPUT_TYPE_HOVER;
    input_static.input_info[INPUT_CODE_RT_ANALOG].input_type = MAPPER_INPUT_TYPE_HOVER;
    settings_init();
#if defined(GCU_VIRTUAL_MAPPER) && GCU_VIRTUAL_MAPPER
    for (unsigned i = 0; i < HOJA_INPUT_MAX_DEFAULT_MAPS; ++i)
    {
        virtual_hoja_config.defaults_switch.maps[i].input = INPUT_CODE_MAX;
        virtual_hoja_config.defaults_gamecube.maps[i].input = INPUT_CODE_MAX;
        virtual_hoja_config.defaults_xinput.maps[i].input = INPUT_CODE_MAX;
        virtual_hoja_config.defaults_snes.maps[i].input = INPUT_CODE_MAX;
        virtual_hoja_config.defaults_n64.maps[i].input = INPUT_CODE_MAX;
        virtual_hoja_config.defaults_sinput.maps[i].input = INPUT_CODE_MAX;
    }
    virtual_hoja_config.defaults_switch.maps[0].input = INPUT_CODE_LX_LEFT;
    virtual_hoja_config.defaults_switch.maps[0].output = SWITCH_CODE_LX_LEFT;
    virtual_hoja_config.defaults_switch.maps[1].input = INPUT_CODE_LY_UP;
    virtual_hoja_config.defaults_switch.maps[1].output = SWITCH_CODE_UP;
    virtual_hoja_config.defaults_switch.maps[2].input = INPUT_CODE_RX_RIGHT;
    virtual_hoja_config.defaults_switch.maps[2].output = SWITCH_CODE_A;
#if defined(HOJA_GCU_R4K_PROGRAMMING_MODE) && HOJA_GCU_R4K_PROGRAMMING_MODE
    virtual_hoja_config.defaults_switch.maps[3].input = INPUT_CODE_SOUTH;
    virtual_hoja_config.defaults_switch.maps[3].output = SWITCH_CODE_A;
    virtual_hoja_config.defaults_switch.maps[4].input = INPUT_CODE_EAST;
    virtual_hoja_config.defaults_switch.maps[4].output = SWITCH_CODE_X;
    virtual_hoja_config.defaults_switch.maps[5].input = INPUT_CODE_WEST;
    virtual_hoja_config.defaults_switch.maps[5].output = SWITCH_CODE_B;
#endif
    virtual_hoja_config.defaults_gamecube.maps[0].input = INPUT_CODE_LT_ANALOG;
    virtual_hoja_config.defaults_gamecube.maps[0].output = GAMECUBE_CODE_L_ANALOG;
    virtual_hoja_config.defaults_xinput.maps[0].input = INPUT_CODE_LX_LEFT;
    virtual_hoja_config.defaults_xinput.maps[0].output = XINPUT_CODE_LX_LEFT;
    virtual_hoja_config.defaults_snes.maps[0].input = INPUT_CODE_LY_UP;
    virtual_hoja_config.defaults_snes.maps[0].output = SNES_CODE_UP;
    virtual_hoja_config.defaults_n64.maps[0].input = INPUT_CODE_LX_LEFT;
    virtual_hoja_config.defaults_n64.maps[0].output = N64_CODE_LX_LEFT;
    virtual_hoja_config.defaults_sinput.maps[0].input = INPUT_CODE_LX_LEFT;
    virtual_hoja_config.defaults_sinput.maps[0].output = SINPUT_CODE_LX_LEFT;
    input_static.input_info[INPUT_CODE_LX_LEFT].input_type = MAPPER_INPUT_TYPE_JOYSTICK;
    input_static.input_info[INPUT_CODE_LY_UP].input_type = MAPPER_INPUT_TYPE_JOYSTICK;
    input_static.input_info[INPUT_CODE_RX_RIGHT].input_type = MAPPER_INPUT_TYPE_JOYSTICK;
    mapper_init();
#endif
#if defined(HOJA_GCU_R4K_RGB_RULES) && HOJA_GCU_R4K_RGB_RULES
    rgb_rules_init();
#endif
#if defined(HOJA_GCU_R4K_TURBO) && HOJA_GCU_R4K_TURBO
    turbo_runtime_init();
#endif
#if defined(HOJA_GCU_R4K_FACE_SEQUENCE) && HOJA_GCU_R4K_FACE_SEQUENCE
    face_sequence_runtime_init();
#endif
    hover_init();
    analog_init();
    for (unsigned i = 0; i < 16; i++) profiles_task(i * PROFILES_TASK_INTERVAL_US);

    char line[160];
    uint64_t time = 0;
    while (fgets(line, sizeof(line), stdin))
    {
        switch (line[0])
        {
#if defined(GCU_VIRTUAL_MAPPER_BENCH) && GCU_VIRTUAL_MAPPER_BENCH
            case '!': bench_mapped_input(); break;
#endif
#if defined(HOJA_GCU_R4K_PROGRAMMING_MODE) && HOJA_GCU_R4K_PROGRAMMING_MODE
            case 'h':
            {
                unsigned source, target;
                assert(sscanf(line + 2, "%u %u", &source, &target) == 2);
                const unsigned before = writes;
                const profiles_remap_result_t result = profiles_programming_remap(
                    profiles_active_index(), (uint8_t)source, (uint8_t)target);
                printf("remap %u %u %d %d\n", result, writes - before,
                       input_config->input_profile_switch[source].output_code,
                       input_config->input_profile_xinput[source].output_code);
                break;
            }
            case 'j':
            {
                unsigned source;
                assert(sscanf(line + 2, "%u", &source) == 1);
                uint8_t output = 0xffu;
                bool allowed = profiles_programming_macro_trigger(
                    profiles_active_index(), (uint8_t)source, &output);
                printf("macro-trigger %u %u\n", allowed ? 1u : 0u, output);
                break;
            }
            case 'k':
            {
                unsigned source, output;
                assert(sscanf(line + 2, "%u %u", &source, &output) == 2);
                assert(source < INPUT_CODE_MAX && output < SWITCH_CODE_MAX);
                input_config->input_profile_switch[source].output_mode = 0u;
                input_config->input_profile_switch[source].output_code = (int8_t)output;
                break; // Test fixture: emulate a fitted HHL digital mapping.
            }
#endif
            case 'R': packet(line + 2); break;
#if defined(HOJA_GCU_R4K_STARTUP_PROFILES) && HOJA_GCU_R4K_STARTUP_PROFILES
            case 'z':
            {
                unsigned mask, capture, reserved;
                assert(sscanf(line + 2, "%u %u %u", &mask, &capture, &reserved) == 3);
                bool selected = profiles_startup_select((uint8_t)mask, capture != 0, reserved != 0);
                printf("startup-selected %u %u\n", selected ? 1u : 0u,
                       profiles_active_index());
                break;
            }
#endif
            case 'G':
            {
                // Synthetic Classic bonds for the official-app coexistence test.
                // No device pairing data is used or printed by this fixture.
                const uint8_t mac1[6] = {2, 1, 2, 3, 4, 5};
                const uint8_t mac2[6] = {2, 6, 7, 8, 9, 10};
                const uint8_t key1[16] = {1, 2, 3, 4};
                const uint8_t key2[16] = {5, 6, 7, 8};
                assert(console_hosts_remember_classic(mac1, key1, 0));
                assert(console_hosts_remember_classic(mac2, key2, 1));
                assert(console_hosts_confirm(mac1, CONSOLE_TYPE_SWITCH_1,
                                             CONSOLE_CONFIRM_OWNER, CONSOLE_WAKE_SWITCH_1));
                assert(console_hosts_confirm(mac2, CONSOLE_TYPE_SWITCH_2,
                                             CONSOLE_CONFIRM_OWNER, CONSOLE_WAKE_SWITCH_2));
                break;
            }
            case 'O':
            {
                uint32_t length = 0;
                const uint8_t *record = record_hal_find(RECORD_HAL_ID_CONSOLE_HOSTS, &length);
                assert(record && length == 120u);
                for (uint32_t i = 0; i < length; ++i)
                    printf("%02x", record[i]);
                putchar('\n');
                break;
            }
            case 'i':
                for (unsigned i = 0; i < sizeof(gamepad_config->reserved); ++i)
                    printf("%02x", gamepad_config->reserved[i]);
                putchar('\n');
                break;
            case 'J': webusb_set_sink(NULL); break; // Same USB endpoint, new session.
            case 'A':
            {
                // SAVE_ALL admitted just before a same-endpoint reconnect.
                const unsigned before = writes;
                const webusb_session_s old = webusb_session_capture();
                live_settings.rgb_configuration_block[RGB_CFB_SIZE - 1u] ^= 1u;
                webusb_set_sink(NULL);
                settings_config_command_session(CFG_BLOCK_GAMEPAD,
                                                GAMEPAD_CMD_SAVE_ALL, 0xffu, old);
                for (unsigned i = 0; i < 25u; ++i)
                    profiles_task((time += PROFILES_TASK_INTERVAL_US));
                printf("stale-save-writes %u\n", writes - before);
                break;
            }
            case 'B':
            {
                const unsigned before = writes;
                uint8_t save[] = {WEBUSB_ID_CONFIG_COMMAND, CFG_BLOCK_GAMEPAD,
                                  GAMEPAD_CMD_SAVE_ALL, 0xffu};
                webusb_command_handler(save, sizeof(save));
                for (unsigned i = 0; i < 25u; ++i)
                    profiles_task((time += PROFILES_TASK_INTERVAL_US));
                printf("fresh-save-writes %u\n", writes - before);
                break;
            }
            case 'K':
            {
                // Negative control: recapture after handoff, as the old
                // dispatcher did, accepts a save from the wrong session.
                const unsigned before = writes;
                live_settings.rgb_configuration_block[RGB_CFB_SIZE - 1u] ^= 1u;
                webusb_set_sink(NULL);
                settings_config_command(CFG_BLOCK_GAMEPAD, GAMEPAD_CMD_SAVE_ALL,
                                        0xffu);
                for (unsigned i = 0; i < 25u; ++i)
                    profiles_task((time += PROFILES_TASK_INTERVAL_US));
                printf("recaptured-save-writes %u\n", writes - before);
                break;
            }
            case 'T': profiles_task((time += PROFILES_TASK_INTERVAL_US)); break;
            case 'H':
                assert(sscanf(line + 2, "%hu %hu", &left_trigger, &right_trigger) == 2);
                hover_task(++simulated_time);
                break;
            case 'S':
                assert(sscanf(line + 2, "%hu %hu %hu %hu", &sticks[0], &sticks[1], &sticks[2], &sticks[3]) == 4);
                for (unsigned i = 0; i < 32; i++) analog_task(simulated_time += 1000);
                break;
            case 'E': imu_read_fails = atoi(line + 2) != 0; break;
            case 'I':
                for (unsigned i = 0; i < 2100; i++) imu_task(simulated_time += 4000);
                break;
            case 'N':
            {
                uint8_t before[IMU_CFB_SIZE];
                memcpy(before, live_settings.imu_configuration_block, sizeof(before));
                const webusb_session_s old = webusb_session_capture();
                webusb_set_sink(NULL);
                imu_config_cmd_session(IMU_CMD_CALIBRATE_START,
                                       webusb_command_confirm_cb, old);
                for (unsigned i = 0; i < 2100u; ++i)
                    imu_task(simulated_time += 4000);
                printf("stale-imu-unchanged %u\n",
                       memcmp(before, live_settings.imu_configuration_block,
                              sizeof(before)) == 0);
                break;
            }
            case 'q':
            {
                // A queued manufacturer's block slice must not write after a
                // same-port USB reconnect. A fresh request must still work.
                const uint32_t index = 32u;
                uint8_t *const target = &live_settings.rgb_configuration_block[index];
                const uint8_t before = *target;
                uint8_t write[] = {WEBUSB_ID_WRITE_CONFIG_BLOCK, CFG_BLOCK_RGB,
                                   1u, (uint8_t)(index / 32u),
                                   (uint8_t)(before ^ 0xa5u)};
                const webusb_session_s old = webusb_session_capture();
                webusb_set_sink(NULL);
                settings_write_config_block_session(CFG_BLOCK_RGB, write,
                                                    sizeof(write), old);
                printf("stale-block-unchanged %u\n", *target == before);
                printf("stale-dispatch-rejected %u\n",
                       !webusb_command_handler_session(old, write,
                                                       sizeof(write)) &&
                       *target == before);
                webusb_command_handler(write, sizeof(write));
                printf("fresh-block-written %u\n", *target == write[4]);
                break;
            }
            case 'c':
            {
                // The production analog/hover handlers must not begin a
                // calibration command from a replaced WebUSB session.
                const webusb_session_s old = webusb_session_capture();
                webusb_set_sink(NULL);
                analog_config->analog_calibration_set = 0;
                _calibration_ch_active = 0;
                analog_config_command_session(ANALOG_CMD_CALIBRATE_STOP,
                                              webusb_command_confirm_cb, old);
                hover_config_command_session(0x7fu, webusb_command_confirm_cb,
                                             old);
                printf("stale-calibration-unchanged %u\n",
                       !analog_config->analog_calibration_set &&
                       !_calibration_ch_active);
                const webusb_session_s current = webusb_session_capture();
                analog_config_command_session(ANALOG_CMD_CALIBRATE_STOP,
                                              webusb_command_confirm_cb, current);
                hover_config_command_session(0x7fu, webusb_command_confirm_cb,
                                             current);
                printf("fresh-calibration-accepted %u\n",
                       analog_config->analog_calibration_set &&
                       _calibration_ch_active == 0xffu);
                break;
            }
#if defined(GCU_VIRTUAL_MAPPER) && GCU_VIRTUAL_MAPPER
            case 'm':
            {
                inputConfigSlot_s *slots = input_config->input_profile_switch;
                slots[INPUT_CODE_LX_LEFT].output_mode = 7u;
                slots[INPUT_CODE_LY_UP].output_mode = 7u;
                slots[INPUT_CODE_RX_RIGHT].output_mode = 7u;
                const webusb_session_s old = webusb_session_capture();
                webusb_set_sink(NULL);
                mapper_config_command_session(MAPPER_CMD_DEFAULT_SWITCH,
                                              webusb_command_confirm_cb, old);
                printf("stale-mapper-unchanged %u\n",
                       slots[INPUT_CODE_LX_LEFT].output_mode == 7u &&
                       slots[INPUT_CODE_LY_UP].output_mode == 7u &&
                       slots[INPUT_CODE_RX_RIGHT].output_mode == 7u);
                const webusb_session_s current = webusb_session_capture();
                mapper_config_command_session(MAPPER_CMD_DEFAULT_SWITCH,
                                              webusb_command_confirm_cb, current);
                printf("fresh-mapper-output-modes %u\n",
                       slots[INPUT_CODE_LX_LEFT].output_code == SWITCH_CODE_LX_LEFT &&
                       slots[INPUT_CODE_LX_LEFT].output_mode == 2u &&
                       slots[INPUT_CODE_LY_UP].output_code == SWITCH_CODE_UP &&
                       slots[INPUT_CODE_LY_UP].output_mode == 1u &&
                       slots[INPUT_CODE_RX_RIGHT].output_code == SWITCH_CODE_A &&
                       slots[INPUT_CODE_RX_RIGHT].output_mode == 0u);
                inputConfigSlot_s *gc = &input_config->input_profile_gamecube[INPUT_CODE_LT_ANALOG];
                gc->output_mode = 7u;
                mapper_config_command_session(MAPPER_CMD_DEFAULT_GAMECUBE,
                                              webusb_command_confirm_cb, current);
                printf("fresh-gamecube-trigger-mode %u\n",
                       gc->output_code == GAMECUBE_CODE_L_ANALOG &&
                       gc->output_mode == 2u);
                input_config->input_profile_xinput[INPUT_CODE_LX_LEFT].output_mode = 7u;
                input_config->input_profile_snes[INPUT_CODE_LY_UP].output_mode = 7u;
                input_config->input_profile_n64[INPUT_CODE_LX_LEFT].output_mode = 7u;
                input_config->input_profile_sinput[INPUT_CODE_LX_LEFT].output_mode = 7u;
                input_config->input_profile_wii_nunchuk[INPUT_CODE_LX_LEFT].output_mode = 7u;
                input_config->input_profile_wii_classic[INPUT_CODE_LX_LEFT].output_mode = 7u;
                input_config->input_profile_wii_sideways[INPUT_CODE_LX_LEFT].output_mode = 7u;
                mapper_config_command_session(MAPPER_CMD_DEFAULT_ALL,
                                              webusb_command_confirm_cb, current);
                printf("fresh-other-default-modes %u\n",
                       input_config->input_profile_xinput[INPUT_CODE_LX_LEFT].output_code == XINPUT_CODE_LX_LEFT &&
                       input_config->input_profile_xinput[INPUT_CODE_LX_LEFT].output_mode == 2u &&
                       input_config->input_profile_snes[INPUT_CODE_LY_UP].output_code == SNES_CODE_UP &&
                       input_config->input_profile_snes[INPUT_CODE_LY_UP].output_mode == 1u &&
                       input_config->input_profile_n64[INPUT_CODE_LX_LEFT].output_code == N64_CODE_LX_LEFT &&
                       input_config->input_profile_n64[INPUT_CODE_LX_LEFT].output_mode == 2u &&
                       input_config->input_profile_sinput[INPUT_CODE_LX_LEFT].output_code == SINPUT_CODE_LX_LEFT &&
                       input_config->input_profile_sinput[INPUT_CODE_LX_LEFT].output_mode == 2u &&
                       input_config->input_profile_wii_nunchuk[INPUT_CODE_LX_LEFT].output_code == WII_CODE_NUNCHUK_X_LEFT &&
                       input_config->input_profile_wii_nunchuk[INPUT_CODE_LX_LEFT].output_mode == 2u &&
                       input_config->input_profile_wii_classic[INPUT_CODE_LX_LEFT].output_code == WII_CODE_CC_LX_LEFT &&
                       input_config->input_profile_wii_classic[INPUT_CODE_LX_LEFT].output_mode == 2u &&
                       input_config->input_profile_wii_sideways[INPUT_CODE_LX_LEFT].output_code == WII_CODE_UP &&
                       input_config->input_profile_wii_sideways[INPUT_CODE_LX_LEFT].output_mode == 1u);
                break;
            }
#endif
            case 'g':
            {
                // The stale gamepad command must neither hold gameplay nor
                // forget a host after a same-port reconnect.
                const webusb_session_s old = webusb_session_capture();
                webusb_set_sink(NULL);
                settings_config_command_session(CFG_BLOCK_GAMEPAD,
                                                GAMEPAD_CMD_HOLD_INPUTS, 1u, old);
                settings_config_command_session(CFG_BLOCK_GAMEPAD,
                                                GAMEPAD_CMD_FORGET_HOST,
                                                CORE_REPORTFORMAT_SWPRO, old);
                printf("stale-gamepad-unchanged %u\n",
                       !virtual_game_hold && virtual_forgets == 0u);
                const webusb_session_s current = webusb_session_capture();
                settings_config_command_session(CFG_BLOCK_GAMEPAD,
                                                GAMEPAD_CMD_HOLD_INPUTS, 1u,
                                                current);
                settings_config_command_session(CFG_BLOCK_GAMEPAD,
                                                GAMEPAD_CMD_FORGET_HOST,
                                                CORE_REPORTFORMAT_SWPRO, current);
                printf("fresh-gamepad-accepted %u\n",
                       virtual_game_hold && virtual_forgets == 1u);
                break;
            }
            case 'u':
            {
                // The closed-case ESP32 route relies on this production
                // manufacturer command reaching the reboot flag only from a
                // live, wired USB request.
                const webusb_session_s stale = webusb_session_capture();
                webusb_set_sink(NULL);
                settings_config_command_session(CFG_BLOCK_GAMEPAD,
                                                GAMEPAD_CMD_ENABLE_BLUETOOTH_UPLOAD,
                                                0u, stale);
                printf("stale-radio-update-rejected %u\n",
                       virtual_reboots == 0u && !virtual_boot_memory.baseband_update);

                core_params.transport_type = GAMEPAD_TRANSPORT_DONGLE;
                const webusb_session_s current = webusb_session_capture();
                settings_config_command_session(CFG_BLOCK_GAMEPAD,
                                                GAMEPAD_CMD_ENABLE_BLUETOOTH_UPLOAD,
                                                0u, current);
                printf("dongle-radio-update-rejected %u\n",
                       virtual_reboots == 0u && !virtual_boot_memory.baseband_update);

                core_params.transport_type = GAMEPAD_TRANSPORT_USB;
                settings_config_command_session(CFG_BLOCK_GAMEPAD,
                                                GAMEPAD_CMD_ENABLE_BLUETOOTH_UPLOAD,
                                                0u, current);
                printf("wired-radio-update-requested %u\n",
                       virtual_reboots == 1u && virtual_boot_memory.baseband_update);
                break;
            }
            case 'v':
            {
                const webusb_session_s stale = webusb_session_capture();
                webusb_set_sink(NULL);
                settings_config_command_session(CFG_BLOCK_GAMEPAD,
                                                GAMEPAD_CMD_RESET_TO_BOOTLOADER,
                                                0u, stale);
                settings_config_command_session(CFG_BLOCK_GAMEPAD,
                                                GAMEPAD_CMD_RESET_TO_ROM_BOOTLOADER,
                                                0u, stale);
                printf("stale-rp-recovery-rejected %u\n",
                       virtual_hoja_bootloader == 0u && virtual_rom_bootloader == 0u);

                virtual_plugged = false;
                webusb_set_sink(&virtual_remote_sink);
                const webusb_session_s remote = webusb_session_capture();
                settings_config_command_session(CFG_BLOCK_GAMEPAD,
                                                GAMEPAD_CMD_RESET_TO_BOOTLOADER,
                                                0u, remote);
                settings_config_command_session(CFG_BLOCK_GAMEPAD,
                                                GAMEPAD_CMD_RESET_TO_ROM_BOOTLOADER,
                                                0u, remote);
                printf("unplugged-rp-recovery-rejected %u\n",
                       virtual_hoja_bootloader == 0u && virtual_rom_bootloader == 0u);

                virtual_plugged = true;
                webusb_set_sink(NULL);
                const webusb_session_s wired = webusb_session_capture();
                settings_config_command_session(CFG_BLOCK_GAMEPAD,
                                                GAMEPAD_CMD_RESET_TO_BOOTLOADER,
                                                0u, wired);
                settings_config_command_session(CFG_BLOCK_GAMEPAD,
                                                GAMEPAD_CMD_RESET_TO_ROM_BOOTLOADER,
                                                0u, wired);
                printf("wired-rp-recovery-requested %u\n",
                       virtual_hoja_bootloader == 1u && virtual_rom_bootloader == 1u);
                break;
            }
            case 'F': write_limit = atoi(line + 2); break;
            case 'P':
            {
                unsigned mac_byte, key_byte;
                assert(sscanf(line + 2, "%u %u", &mac_byte, &key_byte) == 2 &&
                       mac_byte > 0 && mac_byte < 255 && key_byte > 0 && key_byte < 255);
                memset(gamepad_config->host_mac_switch, (int)mac_byte, 6);
                memset(switchpair_config->link_key, (int)key_byte, 16);
                switchpair_config->switchpair_config_version = CFG_BLOCK_SWITCHPAIR_VERSION;
                settings_commit_blocks();
                profiles_queue_switch_pair_capture();
                break;
            }
            case 'C':
            {
                unsigned mac_byte, key_byte;
                assert(sscanf(line + 2, "%u %u", &mac_byte, &key_byte) == 2);
                bool match = true;
                for (unsigned i = 0; i < 6; ++i)
                    match &= gamepad_config->host_mac_switch[i] == mac_byte;
                for (unsigned i = 0; i < 16; ++i)
                    match &= switchpair_config->link_key[i] == key_byte;
                printf("pair-match %u\n", match ? 1u : 0u);
                break;
            }
            case 'W': printf("writes %u\n", writes); break;
            case 'U': printf("capture-status %u\n", profiles_switch_pair_capture_status()); break;
#if defined(HOJA_GCU_R4K_HOST_PROFILE) && HOJA_GCU_R4K_HOST_PROFILE
            case 'Q': profiles_queue_host_profile((uint8_t)atoi(line + 2)); break;
            case 'D': profiles_queue_manual_profile(); break;
            case 'X': profiles_cancel_host_profile(); break;
            case 'V': printf("active-profile %u\n", profiles_active_index()); break;
            case 'Y': printf("handoff-state %u\n", profiles_host_handoff_state()); break;
            case 'M': live_settings.rgb_configuration_block[RGB_CFB_SIZE - 1u] ^= 1u; break;
            case 'Z':
            {
                pthread_t worker;
                assert(pthread_create(&worker, NULL, profile_queue_stress, NULL) == 0);
                for (unsigned i = 0; i < 20000; ++i)
                {
                    profiles_task((time += PROFILES_TASK_INTERVAL_US));
                    assert(profiles_host_handoff_state() <= PROFILES_HOST_HANDOFF_FAILED);
                }
                assert(pthread_join(worker, NULL) == 0);
                profiles_cancel_host_profile();
                for (unsigned i = 0; i < 4; ++i)
                    profiles_task((time += PROFILES_TASK_INTERVAL_US));
                printf("profile-stress %u\n", profiles_active_index());
                break;
            }
#endif
            default: abort();
        }
        puts(".");
    }
}
