#include <assert.h>
#include <stdint.h>
#include <string.h>

#include "floss/floss.h"
#include "hci_nonce.h"
#include "secure_channel.h"

static floss_hci_cmd_cb pending_cb;
static void *pending_ctx;
static floss_err_t enqueue_result;

floss_err_t floss_hci_cmd(uint16_t opcode, const void *params, uint8_t len,
                          floss_hci_cmd_cb cb, void *ctx)
{
    assert(opcode == FLOSS_HCI_LE_RAND && params == NULL && len == 0);
    if (enqueue_result != FLOSS_OK)
        return enqueue_result;
    assert(!pending_cb);
    pending_cb = cb;
    pending_ctx = ctx;
    return FLOSS_OK;
}

static void complete(uint16_t opcode, uint8_t status, const uint8_t *value, uint16_t len)
{
    assert(pending_cb);
    floss_hci_cmd_cb cb = pending_cb;
    void *ctx = pending_ctx;
    pending_cb = NULL;
    pending_ctx = NULL;
    cb(ctx, opcode, status, value, len);
}

int main(void)
{
    gcu_hci_nonce_t state = {0};
    uint8_t out[8] = {0};
    const uint8_t number[8] = {1, 2, 3, 4, 5, 6, 7, 8};
    enqueue_result = FLOSS_ERR_NOMEM;
    assert(!gcu_hci_nonce_request(&state));
    assert(!state.pending);
    enqueue_result = FLOSS_OK;
    assert(gcu_hci_nonce_request(&state));
    assert(!gcu_hci_nonce_request(&state));
    assert(!gcu_hci_nonce_take(&state, out));
    complete(FLOSS_HCI_LE_RAND, 0, number, 7);
    assert(!gcu_hci_nonce_take(&state, out));
    assert(gcu_hci_nonce_request(&state));
    complete(FLOSS_HCI_LE_RAND, 1, number, 8);
    assert(!gcu_hci_nonce_take(&state, out));
    assert(gcu_hci_nonce_request(&state));
    complete(FLOSS_HCI_LE_RAND, 0, out, 8);
    assert(!gcu_hci_nonce_take(&state, out));
    assert(gcu_hci_nonce_request(&state));
    gcu_hci_nonce_cancel(&state);
    assert(!gcu_hci_nonce_request(&state));
    complete(FLOSS_HCI_LE_RAND, 0, number, 8);
    assert(!gcu_hci_nonce_take(&state, out));
    assert(gcu_hci_nonce_request(&state));
    complete(FLOSS_HCI_LE_RAND, 0, number, 8);
    assert(state.ready && !state.pending);
    assert(!gcu_hci_nonce_request(&state));
    assert(gcu_hci_nonce_take(&state, out));
    assert(memcmp(out, number, 8) == 0);
    assert(!state.ready && !gcu_hci_nonce_take(&state, out));
    assert(gcu_hci_nonce_request(&state));
    complete(FLOSS_HCI_LE_RAND, 0, number, 8);
    gcu_hci_nonce_cancel(&state);
    assert(!gcu_hci_nonce_take(&state, out));

    assert(gcu_hci_nonce_request(&state));
    complete(FLOSS_HCI_LE_RAND, 0, number, 8);
    assert(gcu_hci_nonce_take(&state, out));
    uint64_t nonce = 0;
    for (unsigned i = 0; i < 8; ++i)
        nonce |= (uint64_t)out[i] << (8 * i);
    gcu_secure_channel_t channel = {0};
    assert(gcu_secure_channel_open(&channel, 9, 7, nonce, 100, false, false));
    gcu_secure_channel_security(&channel, 9, 7, 4);
    uint8_t ping[14] = {1, GCU_SECURE_OP_PING};
    memcpy(&ping[2], out, 8);
    ping[10] = 1;
    assert(gcu_secure_channel_write(&channel, 9, 7, 4, 101, false, false,
                                    ping, sizeof ping, NULL, NULL) == GCU_SECURE_ACCEPTED);
    gcu_secure_channel_disconnected(&channel, 9, 7);
    assert(!channel.session.active && !channel.nonce);
    return 0;
}
