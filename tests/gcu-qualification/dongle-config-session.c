// Host execution of the production dongle receive and dispatch functions.
// The four function bodies are extracted from bluetooth_hal_floss.c at build time.
#include <assert.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>
#include "usb/webusb.h"

#define BT_HAL_DONGLE_CONFIG_RX_LEN 8
typedef struct {
    uint16_t len;
    uint8_t data[64];
    webusb_session_s session;
} bt_hal_dongle_config_rx_s;

static const webusb_sink_s _bt_hal_dongle_webusb_sink = {0};
static const webusb_sink_s foreign_sink = {0};
static bt_hal_dongle_config_rx_s _dongle_config_rx[BT_HAL_DONGLE_CONFIG_RX_LEN];
static uint8_t _dongle_config_rx_head, _dongle_config_rx_tail;
static const webusb_sink_s *current_sink;
static uint32_t generation = 2u;
static unsigned commands, stopped, raw_reports;
static bool pending;
static bool _dongle_running;
static bool can_send, switch_during_poll;
static unsigned sent, polls;
static unsigned bulk_sends;
static uint64_t fake_time;
#define BT_HAL_DONGLE_CONFIG_SEND_WAIT_US 200000u

webusb_session_s webusb_session_capture(void)
{
    return (webusb_session_s){current_sink, generation};
}
bool webusb_session_current(webusb_session_s ticket)
{
    return ticket.sink == current_sink && ticket.generation == generation;
}
bool webusb_command_handler_session(webusb_session_s ticket,
                                    uint8_t *data, uint32_t size)
{
    if (!webusb_session_current(ticket)) return false;
    assert(size == 2u && data[0] == 1u && data[1] == 2u);
    ++commands;
    return true;
}
static void claim(const webusb_sink_s *sink)
{
    current_sink = sink;
    generation += 2u;
}
uint64_t time_us_64(void) { return fake_time; }
bool _bt_hal_dongle_link_up(void) { return _dongle_running; }
bool dongle_api_gamepad_config_send(const uint8_t *data, uint16_t size)
{
    assert(data && size == 2u);
    if (!can_send) return false;
    ++sent;
    return true;
}
void floss_poll(void)
{
    ++polls;
    fake_time += 1000u;
    if (switch_during_poll)
    {
        switch_during_poll = false;
        claim(&_bt_hal_dongle_webusb_sink);
    }
}
bool dongle_api_gamepad_config_pending(void) { return pending; }
void dongle_api_gamepad_bulk_send(const uint8_t *data, uint16_t size)
{
    assert(data && size == 2u);
    ++bulk_sends;
}
void webusb_stream_stop(void) { ++stopped; }
void webusb_send_rawinput(uint64_t timestamp)
{
    assert(timestamp == 42u);
    ++raw_reports;
}

#include "generated-dongle-config.inc"

int main(void)
{
    const uint8_t packet[64] = {1u, 2u};
    claim(&_bt_hal_dongle_webusb_sink);
    dongle_api_gamepad_hook_config_rx(packet, 2u);
    claim(&_bt_hal_dongle_webusb_sink); // Same sink, new link.
    _bt_hal_dongle_task(42u);
    assert(commands == 0u);

    dongle_api_gamepad_hook_config_rx(packet, 2u);
    _bt_hal_dongle_task(42u);
    assert(commands == 1u);

    pending = true;
    dongle_api_gamepad_hook_config_rx(packet, 2u);
    _bt_hal_dongle_task(42u); // Reply congestion defers this command.
    assert(commands == 1u);
    claim(&_bt_hal_dongle_webusb_sink);
    pending = false;
    _bt_hal_dongle_task(42u);
    assert(commands == 1u); // Reconnect invalidates the deferred packet.

    dongle_api_gamepad_hook_app_unread();
    claim(&_bt_hal_dongle_webusb_sink);
    _bt_hal_dongle_task(42u);
    assert(stopped == 0u);
    dongle_api_gamepad_hook_app_unread();
    _bt_hal_dongle_task(42u);
    assert(stopped == 1u);

    claim(&foreign_sink);
    dongle_api_gamepad_hook_config_rx(packet, 2u);
    dongle_api_gamepad_hook_app_unread();
    assert(_dongle_config_rx_head == _dongle_config_rx_tail);
    _bt_hal_dongle_task(42u);
    assert(commands == 1u && stopped == 1u && raw_reports == 7u);
    // A reply accepted for an old dongle session cannot enter a new link
    // that reuses the same static sink, even if the handoff happens in poll.
    _dongle_running = true;
    claim(&_bt_hal_dongle_webusb_sink);
    webusb_session_s ticket = webusb_session_capture();
    can_send = true;
    assert(_bt_hal_dongle_sink_send_session(ticket, packet, 2u));
    assert(sent == 1u);
    claim(&_bt_hal_dongle_webusb_sink);
    assert(!_bt_hal_dongle_sink_send_session(ticket, packet, 2u));
    assert(sent == 1u);
    ticket = webusb_session_capture();
    can_send = false;
    switch_during_poll = true;
    assert(!_bt_hal_dongle_sink_send_session(ticket, packet, 2u));
    assert(polls == 1u && sent == 1u);
    claim(&foreign_sink);
    assert(!_bt_hal_dongle_sink_send_session(webusb_session_capture(), packet, 2u));
    claim(&_bt_hal_dongle_webusb_sink);
    _dongle_running = true;
    ticket = webusb_session_capture();
    assert(_bt_hal_dongle_sink_send_input_session(ticket, packet, 2u));
    assert(bulk_sends == 1u);
    claim(&_bt_hal_dongle_webusb_sink);
    assert(!_bt_hal_dongle_sink_send_input_session(ticket, packet, 2u));
    assert(bulk_sends == 1u);
    _dongle_running = false;
    assert(!_bt_hal_dongle_sink_send_input_session(webusb_session_capture(), packet, 2u));
    assert(bulk_sends == 1u);
    puts("PASS production dongle queue and reply sink reject obsolete sessions");
}
