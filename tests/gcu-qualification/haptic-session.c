// Host execution of production haptic command/task bodies across reconnects.
#include <assert.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include "usb/webusb.h"

typedef struct { unsigned ticks; } interval_s;
static bool interval_run(uint64_t now, uint32_t period, interval_s *timer)
{
    (void)now;
    (void)period;
    ++timer->ticks;
    return true;
}

static uint32_t _haptic_test_remaining;
static webreport_cmd_confirm_t _test_cb;
static webusb_session_s _test_reply_session;
static uint32_t generation = 2u;
static unsigned current_replies, legacy_replies;

webusb_session_s webusb_session_capture(void)
{
    return (webusb_session_s){NULL, generation};
}
bool webusb_session_current(webusb_session_s ticket)
{
    return ticket.sink == NULL && ticket.generation == generation;
}
static void reconnect(void) { generation += 2u; }
void webusb_command_confirm_cb_session(webusb_session_s ticket, uint8_t block,
                                       uint8_t cmd, bool success, uint8_t *data,
                                       uint32_t size)
{
    assert(block == CFG_BLOCK_HAPTIC && cmd == HAPTIC_CMD_TEST_STRENGTH);
    assert(success && !data && !size);
    if (ticket.generation == generation) ++current_replies;
}
void webusb_command_confirm_cb(uint8_t block, uint8_t cmd, bool success,
                               uint8_t *data, uint32_t size)
{
    (void)block; (void)cmd; (void)success; (void)data; (void)size;
    ++legacy_replies;
}

#include "generated-haptic-commands.inc"

static void run_test(void)
{
    for (unsigned i = 0; i < 125u; ++i) haptics_task(i * 8000u);
}
static void other_callback(uint8_t block, uint8_t cmd, bool success,
                           uint8_t *data, uint32_t size)
{
    assert(block == CFG_BLOCK_HAPTIC && cmd == HAPTIC_CMD_TEST_STRENGTH);
    assert(success && !data && !size);
    ++legacy_replies;
}
int main(void)
{
    webusb_session_s stale_admission = webusb_session_capture();
    reconnect();
    haptic_config_cmd_session(HAPTIC_CMD_TEST_STRENGTH,
                              webusb_command_confirm_cb, stale_admission);
    assert(_haptic_test_remaining == 0u && _test_cb == NULL);
    haptic_config_cmd(HAPTIC_CMD_TEST_STRENGTH, webusb_command_confirm_cb);
    reconnect();
    run_test();
    assert(current_replies == 0u && legacy_replies == 0u);
    haptic_config_cmd(HAPTIC_CMD_TEST_STRENGTH, webusb_command_confirm_cb);
    run_test();
    assert(current_replies == 1u && legacy_replies == 0u);
    haptics_task(0);
    assert(current_replies == 1u);
    haptic_config_cmd(HAPTIC_CMD_TEST_STRENGTH, other_callback);
    run_test();
    assert(current_replies == 1u && legacy_replies == 1u);
    puts("PASS production haptic test replies stay with requesting session");
}
