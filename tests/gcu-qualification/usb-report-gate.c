// Compile the production RP2040 SOF and USB transport callbacks with observable
// USB, scheduler and input shims. This is not a USB peripheral emulator.
#include <assert.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>

typedef struct { uint8_t size; uint8_t data[64]; } core_report_s;
volatile uint8_t sequence_step, ms_counter;
uint32_t _usb_frames;
volatile bool _usb_ready, _usb_sendit;
static bool _usb_hal_mounted;
core_report_s _core_report;

static bool ready, required, send_ok, generator_ok = true, raw_enabled, has_sink;
static uint8_t physical, last_sent;
static unsigned frames, generated, attempts, delivered, marked, raw_count, tasks_run_count;
static unsigned ns2gc_count;

void tasks_mark_frame_isr(void) { ++frames; }
void hhl_tusb_task(void) { ++tasks_run_count; }
void core_ns2gc_usb_task(uint64_t time) { (void)time; ++ns2gc_count; }
bool webusb_outputting_check(void) { return raw_enabled; }
void *webusb_get_sink(void) { return has_sink ? (void *)&has_sink : NULL; }
void webusb_send_rawinput(uint64_t time) { (void)time; ++raw_count; }
bool hhl_tusb_report_ready(void) { return ready; }
bool tasks_get_required_done(void) { return required; }
bool core_get_generated_report(core_report_s *out)
{
    ++generated;
    if (!generator_ok) return false;
    out->size = 2;
    out->data[0] = 0x30;
    out->data[1] = physical;
    return true;
}
bool hhl_tusb_report_send(uint8_t id, const uint8_t *data, uint16_t size)
{
    assert(id == 0x30 && size == 1);
    ++attempts;
    if (send_ok) { last_sent = data[0]; ++delivered; }
    return send_ok;
}
void tasks_mark_sent(void) { ++marked; assert(marked == delivered); }

#include "generated-usb-report.inc"

static void reset(uint32_t interval)
{
    sequence_step = ms_counter = 0;
    _usb_frames = interval;
    _usb_ready = _usb_sendit = false;
    _usb_hal_mounted = true;
    ready = required = send_ok = true;
    generator_ok = true;
    raw_enabled = has_sink = false;
    physical = last_sent = 0;
    frames = generated = attempts = delivered = marked = raw_count = tasks_run_count = 0;
    ns2gc_count = 0;
}

static int compare_gap(const void *left, const void *right)
{
    const unsigned a = *(const unsigned *)left, b = *(const unsigned *)right;
    return (a > b) - (a < b);
}

int main(void)
{
    reset(1);
    _usb_hal_mounted = false;
    _usb_hal_on_sof(1);
    transport_usb_task(1);
    assert(generated == 0 && ns2gc_count == 1);
    reset(1);
    _usb_hal_on_sof(1);
    required = false;
    ready = false;
    transport_usb_task(1);
    assert(generated == 0 && _usb_sendit);
    required = true;
    physical = 41;
    transport_usb_task(2);
    assert(generated == 0 && _usb_sendit);
    ready = true;
    send_ok = false;
    physical = 42;
    transport_usb_task(3);
    assert(generated == 1 && attempts == 1 && delivered == 0 && marked == 0 && !_usb_sendit);
    _usb_hal_on_sof(2);
    send_ok = true;
    physical = 43;
    transport_usb_task(4);
    assert(generated == 2 && delivered == 1 && marked == 1 && last_sent == 43);

    // The configuration stream must coexist with the game-report path.
    raw_enabled = true;
    _usb_hal_on_sof(3);
    physical = 44;
    transport_usb_task(5);
    assert(raw_count == 1 && delivered == 2 && last_sent == 44);
    has_sink = true;
    _usb_hal_on_sof(4);
    transport_usb_task(6);
    assert(raw_count == 1 && delivered == 3);

    reset(8);
    for (unsigned tick = 1; tick <= 6000; ++tick)
    {
        physical = (uint8_t)(tick * 73u + 19u);
        _usb_hal_on_sof(tick);
        unsigned before = delivered;
        transport_usb_task(tick);
        if (delivered != before) assert(last_sent == physical);
    }
    assert(frames == 720 && delivered == 720 && marked == delivered);
    printf("8/8/9 SOF fixture: %u scheduled, %u delivered in 6000 modeled ms\n",
           frames, delivered);

    reset(1);
    unsigned injected_wait = 0, injected_reject = 0, successful = 0;
    unsigned gaps[8192] = {0}, gap_count = 0, last_success = 0;
    for (unsigned tick = 1; tick <= 8192; ++tick)
    {
        _usb_hal_on_sof(tick);
        physical = (uint8_t)(tick * 31u + 7u);
        ready = tick % 11u != 0u;
        required = tick % 13u != 0u;
        send_ok = tick % 7u != 0u;
        generator_ok = tick % 17u != 0u;
        unsigned before = delivered;
        transport_usb_task(tick);
        if (!ready || !required) ++injected_wait;
        if (!send_ok || !generator_ok) ++injected_reject;
        if (delivered != before)
        {
            ++successful;
            assert(last_sent == physical); // Never deliver an older sampled input.
            if (last_success) gaps[gap_count++] = tick - last_success;
            last_success = tick;
        }
    }
    assert(frames == 8192 && marked == delivered && successful > 0 &&
           attempts > delivered && generated > attempts &&
           injected_wait > 0 && injected_reject > 0);
    printf("1ms fault fixture: %u SOFs, %u fresh delivered, %u failed HID sends, %u absent reports\n",
           frames, successful, attempts - delivered, generated - attempts);
    qsort(gaps, gap_count, sizeof(gaps[0]), compare_gap);
    printf("modeled report gap ms min/p50/p95/p99/max=%u/%u/%u/%u/%u\n",
           gaps[0], gaps[gap_count / 2], gaps[gap_count * 95 / 100],
           gaps[gap_count * 99 / 100], gaps[gap_count - 1]);
}
