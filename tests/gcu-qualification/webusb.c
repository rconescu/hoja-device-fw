#include <assert.h>
#include <stdio.h>
#include <string.h>
#include <pthread.h>
#include <stdatomic.h>
#include <sched.h>

#include "hoja.h"
#include "input/imu.h"
#include "input/analog.h"
#include "input/mapper.h"
#include "devices/battery.h"
#include "devices/fuelgauge.h"
#include "usb/webusb.h"
#if defined(HOJA_GCU_R4K_RGB_TELEMETRY) && HOJA_GCU_R4K_RGB_TELEMETRY
#include "rgb_telemetry.h"
#endif
#include "utilities/settings.h"
#include "utilities/interval.h"

extern uint8_t _webusb_focused_hover;
static unsigned analog_reinits, config_commands, static_reads, sends, sink_changes;
static unsigned foreign_sends, newer_sends;
static unsigned alternate_confirms;

static void alternate_confirm(uint8_t block, uint8_t cmd, bool success,
                              uint8_t *data, uint32_t size)
{
    (void)data;
    assert(block == CFG_BLOCK_ANALOG && cmd == 0u && success && size == 0u);
    ++alternate_confirms;
}
static bool handoff_after_foreign_reply;
static bool handoff_before_dispatch;
static unsigned profile_dispatches, legacy_profile_dispatches;
static unsigned newer_ready_calls;
static bool newer_ready = true;
static bool interval_allow = true;
static const webusb_sink_s *handoff_target;
static const webusb_sink_s *input_handoff_target;
static bool stop_input_before_send;
static uint8_t last_reply[64];
static uint16_t reply_size;
static _Thread_local uint32_t fixture_core = 1u;
static atomic_bool queue_producer_done;
static webusb_session_s queue_session;
static const webusb_sink_s foreign_sink;
static const webusb_sink_s newer_sink;
static const webusb_sink_s session_input_sink;
static unsigned session_input_calls, legacy_input_calls;
static bool session_input_handoff;

typedef struct {
    atomic_bool *go;
    webusb_session_s session;
    const webusb_sink_s *replacement;
    bool claimed;
} sink_claim_worker_s;

static void *sink_claim_worker(void *opaque)
{
    sink_claim_worker_s *worker = opaque;
    fixture_core = 0u;
    while (!atomic_load_explicit(worker->go, memory_order_acquire)) sched_yield();
    worker->claimed = webusb_set_sink_if_session(worker->session, worker->replacement);
    return NULL;
}

typedef struct {
    atomic_bool *go;
    bool close_old;
} sink_handoff_worker_s;

static void *sink_handoff_worker(void *opaque)
{
    sink_handoff_worker_s *worker = opaque;
    fixture_core = 0u;
    while (!atomic_load_explicit(worker->go, memory_order_acquire)) sched_yield();
    if (worker->close_old) (void)webusb_set_sink_if_current(&foreign_sink, NULL);
    else webusb_set_sink(&newer_sink);
    return NULL;
}

static void *queue_producer(void *unused)
{
    (void)unused;
    fixture_core = 0u;
    for (unsigned i = 0; i < 2000u; ++i)
    {
        uint8_t reply[] = {0xB4, (uint8_t)i};
        while (!webusb_send_bulk_session(queue_session, reply, sizeof(reply)))
            sched_yield();
    }
    atomic_store(&queue_producer_done, true);
    return NULL;
}

void imu_set_read_mode(imu_mode_t mode) { (void)mode; }
void mapper_app_heard(void) {}
void mapper_hold_game_inputs(bool hold) { (void)hold; ++sink_changes; }
void mapper_webusb_remap_preview_end(void) {}
void mapper_init(void) {}
mapper_input_s mapper_get_translated_input(void) { return (mapper_input_s){0}; }
void imu_access_safe(imu_data_s *out) { memset(out, 0, sizeof *out); }
void analog_access_safe(analog_data_s *out, analog_access_t type)
{
    (void)type;
    memset(out, 0, sizeof *out);
}
void battery_get_status(battery_status_s *out) { memset(out, 0, sizeof *out); }
void fuelgauge_get_status(fuelgauge_status_s *out) { memset(out, 0, sizeof *out); }
bool interval_run(uint64_t timestamp, uint32_t interval, interval_s *state)
{
    (void)timestamp; (void)interval; (void)state;
    return interval_allow;
}
void hover_init(void) {}
void analog_init(void) { ++analog_reinits; }
bool haptics_init(void) { return true; }
void rgb_init(int mode, int brightness) { (void)mode; (void)brightness; }
void anm_authentic_refresh(void) {}
void profiles_webusb(const uint8_t *data, uint32_t size)
{
    (void)data; (void)size;
    ++legacy_profile_dispatches;
}
void profiles_webusb_session(const uint8_t *data, uint32_t size,
                             webusb_session_s session)
{
    (void)data; (void)size;
    if (webusb_session_current(session)) ++profile_dispatches;
}

void webusb_test_before_command_dispatch(void)
{
    if (!handoff_before_dispatch) return;
    handoff_before_dispatch = false;
    webusb_set_sink(&newer_sink);
}
void snapback_capture_arm(uint8_t stick) { (void)stick; }
uint32_t sys_hal_core_num(void) { return fixture_core; }
uint32_t sys_hal_irq_save(void) { return 0; }
void sys_hal_irq_restore(uint32_t state) { (void)state; }
bool hhl_tusb_webusb_report_ready_blocking(int timeout) { (void)timeout; return true; }

bool hhl_tusb_webusb_report_send(const uint8_t *data, uint16_t size)
{
    assert(size <= sizeof(last_reply));
    memcpy(last_reply, data, size);
    reply_size = size;
    ++sends;
    return true;
}

static bool foreign_send(const uint8_t *data, uint16_t size)
{
    ++foreign_sends;
    const bool sent = hhl_tusb_webusb_report_send(data, size);
    if (handoff_after_foreign_reply)
    {
        handoff_after_foreign_reply = false;
        webusb_set_sink(&newer_sink);
    }
    return sent;
}

static bool newer_send(const uint8_t *data, uint16_t size)
{
    ++newer_sends;
    return hhl_tusb_webusb_report_send(data, size);
}

static bool newer_ready_check(int timeout_ms)
{
    (void)timeout_ms;
    ++newer_ready_calls;
    return newer_ready;
}

static bool legacy_input_send(const uint8_t *data, uint16_t size)
{
    ++legacy_input_calls;
    return hhl_tusb_webusb_report_send(data, size);
}

static bool session_input_send(webusb_session_s session,
                               const uint8_t *data, uint16_t size)
{
    ++session_input_calls;
    assert(session.sink == &session_input_sink);
    if (session_input_handoff)
    {
        session_input_handoff = false;
        webusb_set_sink(&newer_sink);
    }
    return webusb_session_current(session) &&
           hhl_tusb_webusb_report_send(data, size);
}

void webusb_test_before_direct_send(void)
{
    if (!handoff_target) return;
    const webusb_sink_s *replacement = handoff_target;
    handoff_target = NULL;
    webusb_set_sink(replacement);
}

void webusb_test_before_deferred_send(void)
{
    webusb_test_before_direct_send();
}

void webusb_test_before_input_send(void)
{
    if (stop_input_before_send)
    {
        stop_input_before_send = false;
        webusb_stream_stop();
    }
    if (!input_handoff_target) return;
    const webusb_sink_s *replacement = input_handoff_target;
    input_handoff_target = NULL;
    webusb_set_sink(replacement);
}

static const webusb_sink_s foreign_sink = {
    .send = foreign_send,
    .send_input = hhl_tusb_webusb_report_send,
    .ready = hhl_tusb_webusb_report_ready_blocking,
};

static const webusb_sink_s newer_sink = {
    .send = newer_send,
    .send_input = hhl_tusb_webusb_report_send,
    .ready = newer_ready_check,
};

static const webusb_sink_s session_input_sink = {
    .send = hhl_tusb_webusb_report_send,
    .send_input = legacy_input_send,
    .send_input_session = session_input_send,
    .ready = hhl_tusb_webusb_report_ready_blocking,
};

static bool settings_send_session(webusb_session_s session,
                                  const uint8_t *data, uint16_t size)
{
    return webusb_session_current(session) &&
           hhl_tusb_webusb_report_send(data, size);
}

static const webusb_sink_s settings_only_sink = {
    .send = hhl_tusb_webusb_report_send,
    .send_input = NULL,
    .ready = hhl_tusb_webusb_report_ready_blocking,
    .send_session = settings_send_session,
};

static bool ready_handoff(int timeout_ms)
{
    (void)timeout_ms;
    webusb_set_sink(&settings_only_sink);
    return true;
}

static const webusb_sink_s ready_handoff_sink = {
    .send = hhl_tusb_webusb_report_send,
    .send_input = hhl_tusb_webusb_report_send,
    .ready = ready_handoff,
};

void fixture_config_command_session(cfg_block_t block, uint8_t command,
                                    uint8_t arg, webusb_session_s session)
{
    if (!webusb_session_current(session)) return;
    assert(block == CFG_BLOCK_GAMEPAD && command == 255 && arg == 255);
    ++config_commands;
}

bool static_config_block_bytes(static_block_t block, uint8_t **data, uint32_t *size)
{
    (void)block; (void)data; (void)size;
    return false;
}

void static_config_read_block(static_block_t block, setting_callback_t callback)
{
    (void)callback;
    assert(block == STATIC_BLOCK_DEVICE);
    ++static_reads;
}

void static_config_read_block_ctx(static_block_t block, setting_callback_ctx_t callback,
                                  void *context)
{
    (void)callback; (void)context;
    assert(block == STATIC_BLOCK_DEVICE);
    ++static_reads;
}

int main(void)
{
    uint8_t short_packets[] = {1, 2, 3, 4, 5};
    webusb_command_handler(NULL, 0);
    for (size_t i = 0; i < sizeof(short_packets); i++)
        webusb_command_handler(short_packets + i, 1);
    assert(!static_reads && !config_commands && !sends && !analog_reinits);

    uint8_t focus[] = {5, 1, MAPPER_INPUT_COUNT - 1};
    webusb_command_handler(focus, sizeof(focus));
    assert(_webusb_focused_hover == MAPPER_INPUT_COUNT - 1);
    focus[2] = 255;
    webusb_command_handler(focus, sizeof(focus));
    assert(_webusb_focused_hover == MAPPER_INPUT_COUNT - 1);

    uint8_t command[] = {4, CFG_BLOCK_GAMEPAD, 255};
    uint8_t info[] = {3, STATIC_BLOCK_DEVICE};
    webusb_command_handler(command, sizeof(command));
    webusb_command_handler(info, sizeof(info));
    assert(config_commands == 1 && static_reads == 1);


    uint8_t *bytes;
    uint32_t length;
    assert(settings_config_block_bytes(CFG_BLOCK_ANALOG, &bytes, &length));
    assert(length == 1024);
    uint8_t sample[] = {2, CFG_BLOCK_ANALOG, 2, 31, 0xa5, 0x5a};
    webusb_command_handler(sample, sizeof(sample));
    assert(bytes[992] == 0xa5 && bytes[993] == 0x5a);
    settings_live_s snapshot = live_settings;

    webusb_command_handler(sample, sizeof(sample) - 1);
    sample[3] = 32;
    webusb_command_handler(sample, sizeof(sample));
    sample[3] = 255;
    webusb_command_handler(sample, sizeof(sample));
    sample[3] = 0;
    sample[2] = 33;
    webusb_command_handler(sample, sizeof(sample));
    assert(!memcmp(&snapshot, &live_settings, sizeof(snapshot)) && !analog_reinits);

    uint8_t finish[] = {2, CFG_BLOCK_ANALOG, 0, 255};
    webusb_command_handler(finish, sizeof(finish));
    assert(analog_reinits == 1);
    uint8_t read[] = {1, CFG_BLOCK_ANALOG};
    webusb_command_handler(read, sizeof(read));
    assert(sends == 33 && reply_size == 4);
    assert(!memcmp(last_reply, (uint8_t[]){1, CFG_BLOCK_ANALOG, 0, 255}, 4));

    uint8_t payload[61] = {0};
    webusb_command_confirm_cb(CFG_BLOCK_ANALOG, 0, true, payload, 61);
    webusb_command_confirm_cb(CFG_BLOCK_ANALOG, 0, true, NULL, 1);
    assert(sends == 33);
    webusb_command_confirm_cb(CFG_BLOCK_ANALOG, 0, true, payload, 60);
    assert(sends == 34 && reply_size == 64 && last_reply[3] == 1);
    webusb_session_s old_command = webusb_session_capture();
    webusb_set_sink(&foreign_sink);
    unsigned foreign_before_command = foreign_sends;
    webusb_command_confirm_owned(webusb_command_confirm_cb, old_command,
                                 CFG_BLOCK_ANALOG, 0, true, NULL, 0);
    assert(foreign_sends == foreign_before_command);
    webusb_command_confirm_owned(alternate_confirm, old_command,
                                 CFG_BLOCK_ANALOG, 0, true, NULL, 0);
    assert(alternate_confirms == 1u);
    webusb_command_confirm_owned(webusb_command_confirm_cb,
                                 webusb_session_capture(), CFG_BLOCK_ANALOG,
                                 0, true, NULL, 0);
    assert(foreign_sends == foreign_before_command + 1u);
    uint8_t fingerprints[] = {WEBUSB_ID_BLOCK_FINGERPRINTS};
    unsigned complete_fingerprint_sends = sends;
    assert(webusb_command_handler_owned(&foreign_sink, fingerprints,
                                        sizeof fingerprints));
    assert(sends == complete_fingerprint_sends + 2u);
    assert(last_reply[0] == WEBUSB_ID_BLOCK_FINGERPRINTS && last_reply[1] == 1u);
    unsigned before_fingerprints = sends;
    unsigned before_newer = newer_sends;
    handoff_after_foreign_reply = true;
    assert(webusb_command_handler_owned(&foreign_sink, fingerprints,
                                        sizeof fingerprints));
    assert(!handoff_after_foreign_reply && webusb_get_sink() == &newer_sink);
    assert(sends == before_fingerprints + 1u && newer_sends == before_newer);
    assert(last_reply[0] == WEBUSB_ID_BLOCK_FINGERPRINTS && last_reply[1] == 0u);
    webusb_set_sink(&foreign_sink);
    unsigned before_config_read = sends;
    before_newer = newer_sends;
    handoff_after_foreign_reply = true;
    assert(webusb_command_handler_owned(&foreign_sink, read, sizeof read));
    assert(!handoff_after_foreign_reply && webusb_get_sink() == &newer_sink);
    assert(sends == before_config_read + 1u && newer_sends == before_newer);
    assert(last_reply[0] == WEBUSB_ID_READ_CONFIG_BLOCK && last_reply[3] == 0u);
    webusb_set_sink(&foreign_sink);
    uint8_t profile_info[] = {WEBUSB_ID_PROFILE, 0u, 0u};
    handoff_before_dispatch = true;
    assert(webusb_command_handler_owned(&foreign_sink, profile_info,
                                        sizeof profile_info));
    assert(!handoff_before_dispatch && webusb_get_sink() == &newer_sink);
    assert(profile_dispatches == 0u && legacy_profile_dispatches == 0u);
    webusb_set_sink(&foreign_sink);
    assert(webusb_command_handler_owned(&foreign_sink, profile_info,
                                        sizeof profile_info));
    assert(profile_dispatches == 1u && legacy_profile_dispatches == 0u);
    focus[2] = 1;
    assert(!webusb_command_handler_owned(NULL, focus, sizeof focus));
    assert(_webusb_focused_hover == MAPPER_INPUT_COUNT - 1);
    unsigned previous_sends = sends;
    webusb_command_handler(read, sizeof read);
    assert(sends == previous_sends);
    uint8_t original_byte = bytes[992];
    sample[2] = 2;
    sample[3] = 31;
    sample[4] = (uint8_t)(original_byte ^ 0xffu);
    webusb_command_handler(sample, sizeof sample);
    assert(bytes[992] == original_byte);
    assert(webusb_command_handler_owned(&foreign_sink, focus, sizeof focus));
    assert(_webusb_focused_hover == 1);
    assert(webusb_command_handler_owned(&foreign_sink, sample, sizeof sample));
    assert(bytes[992] == sample[4]);
    webusb_set_sink(NULL);
    focus[2] = 2;
    assert(!webusb_command_handler_owned(&foreign_sink, focus, sizeof focus));
    assert(_webusb_focused_hover == 1);
    sample[4] = original_byte;
    assert(!webusb_command_handler_owned(&foreign_sink, sample, sizeof sample));
    assert(bytes[992] != original_byte);
    webusb_command_handler(focus, sizeof focus);
    assert(_webusb_focused_hover == 2);
    webusb_set_sink(&foreign_sink);
    webusb_set_sink(&newer_sink);
    unsigned before_stale_release = sink_changes;
    assert(!webusb_set_sink_if_current(&foreign_sink, NULL));
    assert(webusb_get_sink() == &newer_sink);
    assert(sink_changes == before_stale_release);
    assert(webusb_set_sink_if_current(&newer_sink, &foreign_sink));
    assert(webusb_get_sink() == &foreign_sink);
    assert(!webusb_set_sink_if_current(&newer_sink, NULL));
    assert(webusb_set_sink_if_current(&foreign_sink, NULL));
    assert(webusb_get_sink() == NULL);
    webusb_set_sink(&foreign_sink);
    webusb_session_s old_session = webusb_session_capture();
    assert(webusb_session_current(old_session));
    webusb_set_sink(NULL);
    webusb_set_sink(&foreign_sink); // The same sink pointer represents a new link.
    assert(!webusb_session_current(old_session));
    uint8_t old_reply[] = {0xB4, 1, 0, 0, 0};
    previous_sends = sends;
    assert(!webusb_send_bulk_session(old_session, old_reply, sizeof old_reply));
    assert(sends == previous_sends);
    webusb_session_s new_session = webusb_session_capture();
    assert(webusb_send_bulk_session(new_session, old_reply, sizeof old_reply));
    assert(sends == previous_sends + 1);
    webusb_command_confirm_cb_session(old_session, CFG_BLOCK_GAMEPAD, 255,
                                      true, NULL, 0);
    assert(sends == previous_sends + 1);
    webusb_command_confirm_cb_session(new_session, CFG_BLOCK_GAMEPAD, 255,
                                      true, NULL, 0);
    assert(sends == previous_sends + 2 && last_reply[0] == WEBUSB_ID_CONFIG_COMMAND);
    previous_sends = sends;
    fixture_core = 0u;
    assert(webusb_send_bulk_session(new_session, old_reply, sizeof(old_reply)));
    fixture_core = 1u;
    assert(sends == previous_sends);
    webusb_drain_replies();
    assert(sends == previous_sends + 1 && last_reply[0] == 0xB4);
    fixture_core = 0u;
    assert(webusb_send_bulk_session(new_session, old_reply, sizeof(old_reply)));
    fixture_core = 1u;
    webusb_set_sink(NULL);
    webusb_set_sink(&foreign_sink);
    previous_sends = sends;
    webusb_drain_replies();
    assert(sends == previous_sends); // Old session's queued reply was discarded.
    webusb_session_s deferred_handoff = webusb_session_capture();
    fixture_core = 0u;
    assert(webusb_send_bulk_session(deferred_handoff, old_reply, sizeof old_reply));
    fixture_core = 1u;
    previous_sends = sends;
    handoff_target = &newer_sink;
    webusb_drain_replies();
    assert(sends == previous_sends && webusb_get_sink() == &newer_sink);
    webusb_set_sink(&foreign_sink);
    queue_session = webusb_session_capture();
    previous_sends = sends;
    pthread_t producer;
    assert(pthread_create(&producer, NULL, queue_producer, NULL) == 0);
    while (!atomic_load(&queue_producer_done) || sends < previous_sends + 2000u)
    {
        webusb_drain_replies();
        sched_yield();
    }
    assert(pthread_join(producer, NULL) == 0);
    assert(sends == previous_sends + 2000u);
    // Secure settings sessions drain delayed replies without activating the
    // normal 8 ms input stream or blocking on its ready check.
    webusb_set_sink(&settings_only_sink);
    webusb_session_s settings_session = webusb_session_capture();
    previous_sends = sends;
    fixture_core = 0u;
    assert(webusb_send_bulk_session(settings_session, old_reply, sizeof old_reply));
    fixture_core = 1u;
    webusb_send_rawinput(100000u);
    assert(sends == previous_sends + 1u && last_reply[0] == 0xB4u);
    webusb_set_sink(&foreign_sink);
    webusb_session_s queued_command = webusb_session_capture();
    webusb_set_sink(NULL);
    webusb_set_sink(&foreign_sink);
    uint8_t current_byte = bytes[992];
    sample[4] = (uint8_t)(current_byte ^ 0x5au);
    assert(!webusb_command_handler_session(queued_command, sample, sizeof sample));
    assert(bytes[992] == current_byte);
    webusb_session_s current_command = webusb_session_capture();
    assert(webusb_command_handler_session(current_command, sample, sizeof sample));
    assert(bytes[992] == sample[4]);
    sample[4] = current_byte;
    assert(webusb_command_handler_session(current_command, sample, sizeof sample));
    webusb_session_s older_claim = webusb_session_capture();
    webusb_set_sink(&foreign_sink);
    assert(!webusb_set_sink_if_session(older_claim, NULL));
    assert(webusb_get_sink() == &foreign_sink);
    assert(webusb_set_sink_if_session(webusb_session_capture(), NULL));
    assert(webusb_get_sink() == NULL);
    webusb_set_sink(&foreign_sink);
    webusb_session_s handoff_ticket = webusb_session_capture();
    unsigned old_count = foreign_sends;
    unsigned new_count = newer_sends;
    handoff_target = &newer_sink;
    assert(!webusb_send_bulk_session(handoff_ticket, old_reply, sizeof old_reply));
    assert(webusb_get_sink() == &newer_sink);
    assert(foreign_sends == old_count && newer_sends == new_count);
    assert(!webusb_session_current(handoff_ticket));
    webusb_set_sink(NULL);
    webusb_session_s usb_handoff_ticket = webusb_session_capture();
    previous_sends = sends;
    handoff_target = &newer_sink;
    assert(!webusb_send_bulk_session(usb_handoff_ticket, old_reply, sizeof old_reply));
    assert(sends == previous_sends && webusb_get_sink() == &newer_sink);
    webusb_set_sink(&settings_only_sink);
    webusb_session_s stale_settings = webusb_session_capture();
    previous_sends = sends;
    handoff_target = &settings_only_sink;
    assert(!webusb_send_bulk_session(stale_settings, old_reply, sizeof old_reply));
    assert(sends == previous_sends && webusb_get_sink() == &settings_only_sink);
    assert(!webusb_session_current(stale_settings));
    webusb_set_sink(NULL);
    webusb_set_sink(&ready_handoff_sink);
    assert(webusb_command_handler_owned(&ready_handoff_sink, focus, sizeof focus));
    previous_sends = sends;
    webusb_send_rawinput(192000u);
    assert(webusb_get_sink() == &settings_only_sink && sends == previous_sends);
    // An input stream handoff to a settings-only sink must not call its
    // absent input callback, or redirect an old input report to a new owner.
    webusb_set_sink(&foreign_sink);
    assert(webusb_command_handler_owned(&foreign_sink, focus, sizeof focus));
    previous_sends = sends;
    input_handoff_target = &settings_only_sink;
    webusb_send_rawinput(200000u);
    assert(!input_handoff_target && webusb_get_sink() == &settings_only_sink);
    assert(sends == previous_sends);
    webusb_set_sink(&foreign_sink);
    assert(webusb_command_handler_owned(&foreign_sink, focus, sizeof focus));
    previous_sends = sends;
    input_handoff_target = &newer_sink;
    webusb_send_rawinput(208000u);
    assert(!input_handoff_target && webusb_get_sink() == &newer_sink);
    assert(sends == previous_sends);
    webusb_set_sink(NULL);
    // Reconnecting transports use their session-aware input callback at the
    // final send boundary, even if a legacy input callback also exists.
    webusb_set_sink(&session_input_sink);
    assert(webusb_command_handler_owned(&session_input_sink, focus, sizeof focus));
    previous_sends = sends;
    webusb_send_rawinput(256000u);
    assert(session_input_calls == 1u && legacy_input_calls == 0u);
    assert(sends == previous_sends + 1u);
    session_input_handoff = true;
    previous_sends = sends;
    webusb_send_rawinput(264000u);
    assert(session_input_calls == 2u && legacy_input_calls == 0u);
    assert(!session_input_handoff && webusb_get_sink() == &newer_sink);
    assert(sends == previous_sends);
    webusb_set_sink(NULL);
    // Readiness can be cached while the 8 ms input interval has not elapsed.
    // Reclaiming a different sink must not reuse the previous link's ready.
    webusb_set_sink(&foreign_sink);
    assert(webusb_command_handler_owned(&foreign_sink, focus, sizeof focus));
    interval_allow = false;
    webusb_send_rawinput(216000u);
    webusb_set_sink(&newer_sink);
    newer_ready = false;
    unsigned before_ready = newer_ready_calls;
    previous_sends = sends;
    interval_allow = true;
    webusb_send_rawinput(224000u);
    assert(newer_ready_calls == before_ready + 1u);
    assert(sends == previous_sends && !webusb_outputting_check());
    newer_ready = true;
    webusb_set_sink(NULL);
    // A stream stop after report construction must suppress that old report.
    webusb_set_sink(&foreign_sink);
    assert(webusb_command_handler_owned(&foreign_sink, focus, sizeof focus));
    stop_input_before_send = true;
    previous_sends = sends;
    webusb_send_rawinput(248000u);
    assert(!stop_input_before_send && !webusb_outputting_check());
    assert(sends == previous_sends);
    webusb_set_sink(NULL);
    // Stopping and restarting the live stream on the same connection also
    // invalidates readiness cached before that stop.
    webusb_set_sink(&newer_sink);
    assert(webusb_command_handler_owned(&newer_sink, focus, sizeof focus));
    interval_allow = false;
    webusb_send_rawinput(232000u);
    webusb_stream_stop();
    assert(webusb_command_handler_owned(&newer_sink, focus, sizeof focus));
    newer_ready = false;
    before_ready = newer_ready_calls;
    previous_sends = sends;
    interval_allow = true;
    webusb_send_rawinput(240000u);
    assert(newer_ready_calls == before_ready + 1u);
    assert(sends == previous_sends && !webusb_outputting_check());
    newer_ready = true;
    webusb_set_sink(NULL);
    // Two transports may observe the same empty session. Exactly one may
    // claim it, even when they try from different cores at the same time.
    for (unsigned i = 0; i < 200u; ++i)
    {
        webusb_session_s empty = webusb_session_capture();
        assert(empty.sink == NULL);
        atomic_bool go = ATOMIC_VAR_INIT(false);
        sink_claim_worker_s first = {&go, empty, &foreign_sink, false};
        sink_claim_worker_s second = {&go, empty, &newer_sink, false};
        pthread_t a, b;
        assert(pthread_create(&a, NULL, sink_claim_worker, &first) == 0);
        assert(pthread_create(&b, NULL, sink_claim_worker, &second) == 0);
        atomic_store_explicit(&go, true, memory_order_release);
        assert(pthread_join(a, NULL) == 0 && pthread_join(b, NULL) == 0);
        assert(first.claimed != second.claimed);
        assert(webusb_get_sink() == (first.claimed ? &foreign_sink : &newer_sink));
        webusb_set_sink(NULL);
    }
    // A stale close must never erase a newer unconditional owner, regardless
    // of which setter wins the race to claim the old generation first.
    for (unsigned i = 0; i < 200u; ++i)
    {
        webusb_set_sink(&foreign_sink);
        atomic_bool go = ATOMIC_VAR_INIT(false);
        sink_handoff_worker_s close = {&go, true};
        sink_handoff_worker_s newer = {&go, false};
        pthread_t a, b;
        assert(pthread_create(&a, NULL, sink_handoff_worker, &close) == 0);
        assert(pthread_create(&b, NULL, sink_handoff_worker, &newer) == 0);
        atomic_store_explicit(&go, true, memory_order_release);
        assert(pthread_join(a, NULL) == 0 && pthread_join(b, NULL) == 0);
        assert(webusb_get_sink() == &newer_sink);
        webusb_set_sink(NULL);
    }
    // Keep the manufacturer's callback-only API functional for older callers.
    webusb_command_handler(focus, sizeof focus);
    previous_sends = sends;
    settings_return_config_block(CFG_BLOCK_ANALOG, webusb_send_bulk);
    assert(sends == previous_sends + 33u && reply_size == 4u);
    assert(last_reply[0] == WEBUSB_ID_READ_CONFIG_BLOCK && last_reply[3] == 255u);
#if defined(HOJA_GCU_R4K_RGB_TELEMETRY) && HOJA_GCU_R4K_RGB_TELEMETRY
    webusb_set_sink(&foreign_sink);
    uint8_t led_request[] = {0xB9, 1, 0};
    unsigned led_sends = sends;
    assert(webusb_command_handler_session(webusb_session_capture(), led_request, sizeof led_request));
    assert(sends == led_sends + 1u && reply_size == 42u && last_reply[2] == 0u);
    rgb_s led_frame[12] = {0};
    led_frame[7] = (rgb_s){.r = 10, .g = 20, .b = 30};
    gcu_rgb_telemetry_publish(led_frame);
    assert(webusb_command_handler_session(webusb_session_capture(), led_request, sizeof led_request));
    assert(reply_size == 42u && last_reply[2] == 1u);
    assert(last_reply[27] == 10u && last_reply[28] == 20u && last_reply[29] == 30u);
    led_request[2] = 1;
    led_sends = sends;
    assert(!webusb_command_handler_session(webusb_session_capture(), led_request, sizeof led_request));
    assert(sends == led_sends);
#endif
    puts("PASS compiled WebUSB dispatch, session replies and cross-core deferred queue");
}
