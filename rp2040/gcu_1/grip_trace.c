#include "grip_trace.h"

#include <string.h>

#if defined(HOJA_GCU_R4K_GRIP_VISUAL) && HOJA_GCU_R4K_GRIP_VISUAL
#if defined(GCU_GRIP_TRACE_HOST_TEST)
extern void gcu_grip_trace_visual_emit(uint8_t code);
#else
#include "devices/rgb.h"
static void gcu_grip_trace_visual_emit(uint8_t code)
{
    rgb_s color = (rgb_s){.r = 0xFF, .g = 0x20, .b = 0xA0}; // unknown
    switch (code) {
        case 2: color = COLOR_CYAN; break;   // local ACL close
        case 3: color = COLOR_BLUE; break;   // connection timeout
        case 4: color = COLOR_ORANGE; break; // remote power-off
        case 5: color = COLOR_RED; break;    // remote user close
        case 6: color = COLOR_PURPLE; break; // peer-first HID channel close
        case 7: color = COLOR_GREEN; break;  // HID virtual-cable-unplug
        case 8: color = COLOR_RED; break;    // startup power gate
        case 9: color = COLOR_PURPLE; break; // startup bond/host gate
        case 10: color = COLOR_CYAN; break;  // startup radio/advertising gate
        case 11: color = COLOR_PINK; break;  // startup mode was ineligible
        case 12: color = (rgb_s){.r = 0x00, .g = 0xff, .b = 0x80}; break; // peer close, then local ACL close
        case 17: color = COLOR_GREEN; break; // explicit remote L2CAP channel disconnect
        case 18: color = COLOR_GREEN; break; // HCI accepted advertising through its full window
        default: break;                     // other reason
    }
    rgb_send_notification(color);
}
#endif
#define VISUAL_SETTLE_US 750000u
#define VISUAL_FOLLOWUP_US 2000000u // Leave the previous 1.4 s notification time to finish.
#define VISUAL_HOLD_US   8000000u
static uint32_t _visual_started_us;
static uint32_t _visual_wait_us;
static uint8_t _visual_code;
static bool _visual_shown;
static uint16_t _peer_close_handle;
static uint32_t _peer_close_us;

static bool _startup_visual(uint8_t code)
{
    return (code >= 8 && code <= 11) || code == 18;
}

static uint8_t _visual_candidate(uint8_t event, uint8_t detail, uint16_t aux, uint32_t now_us)
{
    if (event == GCU_GRIP_TRACE_WAKE_STAGE) {
        if (detail == GCU_WAKE_TRACE_ADV_STARTED)
            return aux ? 8 : 18; // An early power abort can hide yellow.
        if (detail == GCU_WAKE_TRACE_MODE)
            return 11;
        if (detail == GCU_WAKE_TRACE_CLASSIC_BOND ||
            detail == GCU_WAKE_TRACE_NATIVE_BOND ||
            detail == GCU_WAKE_TRACE_HOST_CHOICE)
            return 9;
        if (detail == GCU_WAKE_TRACE_POWER_SNAPSHOT ||
            detail == GCU_WAKE_TRACE_PMIC_SOURCE ||
            detail == GCU_WAKE_TRACE_BATTERY_RELEASE_POWER ||
            detail == GCU_WAKE_TRACE_BATTERY_RESERVE ||
            detail == GCU_WAKE_TRACE_WAKE_RELEASE_POWER)
            return 8;
        return 10;
    }
    if (event == GCU_GRIP_TRACE_HID_CONTROL && detail == 5u) return 7;
    if (event == GCU_GRIP_TRACE_HID_CHANNEL_CLOSE && !(detail & 2u)) {
        _peer_close_handle = aux;
        _peer_close_us = now_us;
        return (detail & 4u) ? 17 : 6;
    }
    if (event == GCU_GRIP_TRACE_GAP_DISCONNECT && aux != 0xffffu &&
        aux == _peer_close_handle) {
        const bool matching_local_close = detail == 0x16u &&
            (uint32_t)(now_us - _peer_close_us) < VISUAL_HOLD_US;
        _peer_close_handle = 0xffffu;
        if (matching_local_close) return 12;
    }
    if (event != GCU_GRIP_TRACE_HID_DISCONNECT &&
        event != GCU_GRIP_TRACE_GAP_DISCONNECT) return 0;
    if (detail == 0x13u) return 5;
    if (detail == 0x15u) return 4;
    if (detail == 0x08u) return 3;
    if (detail == 0x16u) return 2;
    return 1;
}
#endif

#if defined(GCU_GRIP_TRACE_HOST_TEST)
#include <assert.h>
#include <pthread.h>
typedef pthread_mutex_t critical_section_t;
static void critical_section_init(critical_section_t *lock) { assert(!pthread_mutex_init(lock, NULL)); }
static void critical_section_enter_blocking(critical_section_t *lock) { assert(!pthread_mutex_lock(lock)); }
static void critical_section_exit(critical_section_t *lock) { assert(!pthread_mutex_unlock(lock)); }
#define GRIP_RETAINED
extern uint32_t time_us_32(void);
#else
#include "pico/platform/sections.h"
#include "pico/sync.h"
#include "pico/time.h"
#define GRIP_RETAINED __attribute__((section(".uninitialized_data.gcu_grip_trace")))
#endif

enum { RING_LEN = 16, PAGE_LEN = 7, TRACE_ID = 0xB8, TRACE_VERSION = 1 };
#define TRACE_MAGIC 0x31505247u // "GRP1" in little-endian RAM

typedef struct {
    uint32_t time_us;
    uint16_t aux;
    uint8_t event;
    uint8_t detail;
} trace_event_s;

typedef struct {
    uint32_t magic;
    uint32_t magic_inverse;
    uint32_t next;
    trace_event_s ring[RING_LEN];
} trace_keep_s;

// Pico's NOLOAD section survives an RP2040 software reset while RAM remains
// powered. A battery ship-mode shutdown does not preserve it.
static trace_keep_s GRIP_RETAINED _keep;
static critical_section_t _lock;
static bool _ready;

void gcu_grip_trace_init(void)
{
    critical_section_init(&_lock);
    if (_keep.magic != TRACE_MAGIC || _keep.magic_inverse != ~TRACE_MAGIC) {
        memset(&_keep, 0, sizeof(_keep));
        _keep.magic = TRACE_MAGIC;
        _keep.magic_inverse = ~TRACE_MAGIC;
    }
    _ready = true;
#if defined(HOJA_GCU_R4K_GRIP_VISUAL) && HOJA_GCU_R4K_GRIP_VISUAL
    _visual_code = 0;
    _visual_shown = false;
    _visual_wait_us = VISUAL_SETTLE_US;
    _peer_close_handle = 0xffffu;
    _peer_close_us = 0;
#endif
    gcu_grip_trace_note(GCU_GRIP_TRACE_BOOT, 0, 0);
}

void gcu_grip_trace_note(uint8_t event, uint8_t detail, uint16_t aux)
{
    if (!_ready) return;
    critical_section_enter_blocking(&_lock);
    trace_event_s *slot = &_keep.ring[_keep.next % RING_LEN];
    slot->time_us = time_us_32();
    slot->aux = aux;
    slot->event = event;
    slot->detail = detail;
    ++_keep.next;
#if defined(HOJA_GCU_R4K_GRIP_VISUAL) && HOJA_GCU_R4K_GRIP_VISUAL
    const bool new_peer_close = event == GCU_GRIP_TRACE_HID_CHANNEL_CLOSE &&
        !(detail & 2u) && aux != 0xffffu && aux != _peer_close_handle;
    const bool matching_peer_gap = event == GCU_GRIP_TRACE_GAP_DISCONNECT &&
        aux != 0xffffu && aux == _peer_close_handle;
    const uint8_t candidate = _visual_candidate(event, detail, aux, slot->time_us);
    if (candidate) {
        // The Bluetooth task may start only after a slow wake-radio attempt.
        // Do not replace an as-yet unseen startup failure with a later Classic
        // link timeout simply because the eight-second window elapsed.
        const bool pending_startup = _startup_visual(_visual_code) && !_visual_shown &&
            event != GCU_GRIP_TRACE_WAKE_STAGE;
        const bool followup = matching_peer_gap &&
            (_visual_code == 6 || _visual_code == 17) && _visual_shown;
        if (pending_startup) {
            // Keep the admission result; later link events remain in the ring.
        } else if (!_visual_code || (uint32_t)(slot->time_us - _visual_started_us) >= VISUAL_HOLD_US ||
            followup || matching_peer_gap || new_peer_close) {
            _visual_started_us = slot->time_us;
            _visual_code = candidate;
            _visual_shown = false;
            _visual_wait_us = followup ? VISUAL_FOLLOWUP_US : VISUAL_SETTLE_US;
        } else if (!_visual_shown && candidate > _visual_code) {
            _visual_code = candidate;
        }
    }
#endif
    critical_section_exit(&_lock);
}

#if defined(HOJA_GCU_R4K_GRIP_VISUAL) && HOJA_GCU_R4K_GRIP_VISUAL
void gcu_grip_trace_visual_task(uint32_t now_us)
{
    uint8_t emit = 0;
    critical_section_enter_blocking(&_lock);
    if (_ready && _visual_code) {
        const uint32_t elapsed = now_us - _visual_started_us;
        // A failed startup can spend more than eight seconds waiting for the
        // bridge before the Bluetooth task first runs. Show its one-shot cue
        // on that first task pass; keep the existing eight-second link window.
        if ((elapsed < VISUAL_HOLD_US || _startup_visual(_visual_code)) &&
            elapsed >= _visual_wait_us && !_visual_shown) {
            emit = _visual_code;
            _visual_shown = true;
            // Start the hold window when the cue is handed to RGB, not when
            // the wake hook recorded it. A slow boot can exceed eight seconds
            // before this task runs; the next Classic timeout must not replace
            // the notification before an RGB frame actually displays it.
            if (_startup_visual(emit))
                _visual_started_us = now_us;
        }
    }
    critical_section_exit(&_lock);
    if (emit) gcu_grip_trace_visual_emit(emit);
}
#endif

bool gcu_grip_trace_page(uint8_t page, uint8_t out[64])
{
    if (!_ready || page > 2 || !out) return false;
    memset(out, 0, 64);
    critical_section_enter_blocking(&_lock);
    const uint32_t next = _keep.next;
    const uint32_t total = next < RING_LEN ? next : RING_LEN;
    const uint32_t first = next - total;
    const uint32_t offset = page * PAGE_LEN;
    const uint32_t count = offset < total ?
        ((total - offset) < PAGE_LEN ? total - offset : PAGE_LEN) : 0;
    out[0] = TRACE_ID;
    out[1] = TRACE_VERSION;
    out[2] = page;
    out[3] = (uint8_t)count;
    for (unsigned i = 0; i < 4; ++i)
        out[4 + i] = (uint8_t)(next >> (8 * i));
    for (uint32_t i = 0; i < count; ++i) {
        const trace_event_s *slot = &_keep.ring[(first + offset + i) % RING_LEN];
        uint8_t *dst = &out[8 + i * 8];
        for (unsigned b = 0; b < 4; ++b)
            dst[b] = (uint8_t)(slot->time_us >> (8 * b));
        dst[4] = slot->event;
        dst[5] = slot->detail;
        dst[6] = (uint8_t)slot->aux;
        dst[7] = (uint8_t)(slot->aux >> 8);
    }
    critical_section_exit(&_lock);
    return true;
}
