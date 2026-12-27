/* Compile against a disposable FLOSS source tree. This includes the real SMP
 * store path so failure injection exercises its cache and readback logic. */
#include <assert.h>
#include <stdarg.h>
#include <stdio.h>
#include <string.h>

#include "src/le/floss_smp.c"

static uint8_t flash_bonds[FLOSS_MAX_BONDS][SMP_BOND_REC_LEN];
static bool flash_valid[FLOSS_MAX_BONDS];
static bool fail_write;
static bool silent_write;
static bool fail_delete;
static bool silent_delete;
static floss_smp_evt_t last_event;
static unsigned event_count;

void floss_timer_stop(floss_timer_t *timer)
{
    (void)timer;
}

bool floss_smp_rpa_matches(const uint8_t irk[16], const floss_addr_t *rpa)
{
    (void)irk;
    (void)rpa;
    return false;
}

static void bond_event(const floss_smp_evt_t *event, void *user)
{
    (void)user;
    last_event = *event;
    event_count++;
}

int floss_hal_store_read(uint16_t key, void *buf, uint16_t len)
{
    unsigned idx = key - FLOSS_SMP_STORE_KEY_BOND_BASE;
    if (idx >= FLOSS_MAX_BONDS || !flash_valid[idx])
        return FLOSS_ERR_NOT_FOUND;
    unsigned n = len < SMP_BOND_REC_LEN ? len : SMP_BOND_REC_LEN;
    memcpy(buf, flash_bonds[idx], n);
    return (int)n;
}

floss_err_t floss_hal_store_write(uint16_t key, const void *buf, uint16_t len)
{
    unsigned idx = key - FLOSS_SMP_STORE_KEY_BOND_BASE;
    if (idx >= FLOSS_MAX_BONDS || len != SMP_BOND_REC_LEN)
        return FLOSS_ERR_INVALID;
    if (fail_write)
        return FLOSS_ERR_IO;
    if (!silent_write)
    {
        memcpy(flash_bonds[idx], buf, len);
        flash_valid[idx] = true;
    }
    return FLOSS_OK;
}

floss_err_t floss_hal_store_delete(uint16_t key)
{
    unsigned idx = key - FLOSS_SMP_STORE_KEY_BOND_BASE;
    if (idx >= FLOSS_MAX_BONDS)
        return FLOSS_ERR_INVALID;
    if (fail_delete)
        return FLOSS_ERR_IO;
    if (!silent_delete)
        flash_valid[idx] = false;
    return FLOSS_OK;
}

const char *floss_err_str(floss_err_t err)
{
    (void)err;
    return "injected";
}

void floss_log(floss_mod_t mod, uint8_t level, const char *fmt, ...)
{
    (void)mod;
    (void)level;
    (void)fmt;
}

static floss_smp_bond_t sample(unsigned id)
{
    floss_smp_bond_t bond = {0};
    bond.addr_type = 1;
    bond.addr.b[0] = (uint8_t)id;
    bond.key_size = 16;
    bond.flags = FLOSS_SMP_BOND_SC | FLOSS_SMP_BOND_AUTHENTICATED;
    memset(bond.ltk, (int)id, sizeof bond.ltk);
    return bond;
}

int main(void)
{
    floss_smp_bond_t first = sample(1);
    int idx = smp_bond_save(&first);
    assert(idx == 0 && s_bond_valid[0] && flash_valid[0]);
    s_conns[0].used = true;
    s_conns[0].bond = 0;
    s_conns[0].enc_bond = 0;

    floss_smp_bond_t replacement = sample(1);
    replacement.ltk[0] = 0xEE;
    fail_write = true;
    assert(smp_bond_save(&replacement) < 0);
    assert(!s_bond_valid[0]);
    assert(s_conns[0].bond == -1 && s_conns[0].enc_bond == -1);
    fail_write = false;
    floss_smp_bond_t unrelated = sample(9);
    assert(smp_bond_save(&unrelated) == 1);
    flash_valid[1] = false; /* Remove the unrelated test record before reboot. */
    smp_bonds_load();
    assert(s_bond_valid[0] && s_bonds[0].ltk[0] == 1);

    silent_write = true;
    assert(smp_bond_save(&replacement) < 0);
    assert(!s_bond_valid[0]);
    silent_write = false;
    smp_bonds_load();
    assert(s_bond_valid[0] && s_bonds[0].ltk[0] == 1);

    assert(smp_bond_save(&replacement) == 0);
    smp_bonds_load();
    assert(s_bonds[0].ltk[0] == 0xEE);

    floss_smp_bond_t second = sample(2);
    assert(smp_bond_save(&second) == 1);
    s_conns[0].bond = 0;
    s_conns[0].enc_bond = 0;
    fail_write = true;
    smp_bond_touch(0);
    assert(!s_bond_valid[0]);
    assert(s_conns[0].bond == -1 && s_conns[0].enc_bond == -1);
    fail_write = false;
    smp_bonds_load();
    assert(s_bond_valid[0] && s_bonds[0].ltk[0] == 0xEE);

    for (unsigned id = 2; id <= FLOSS_MAX_BONDS; id++)
    {
        floss_smp_bond_t bond = sample(id);
        assert(smp_bond_save(&bond) == (int)id - 1);
    }
    floss_smp_bond_t overflow = sample(FLOSS_MAX_BONDS + 1);
    assert(smp_bond_save(&overflow) < 0);
    smp_bonds_load();
    for (unsigned id = 1; id <= FLOSS_MAX_BONDS; id++)
        assert(s_bond_valid[id - 1] && s_bonds[id - 1].addr.b[0] == id);

    s_listeners[0].fn = bond_event;
    fail_delete = true;
    assert(floss_smp_bond_delete(first.addr_type, &first.addr) == FLOSS_ERR_IO);
    assert(!s_bond_valid[0] && event_count == 0);
    fail_delete = false;
    smp_bonds_load();
    assert(s_bond_valid[0]);
    silent_delete = true;
    assert(floss_smp_bond_delete(first.addr_type, &first.addr) == FLOSS_ERR_IO);
    assert(!s_bond_valid[0] && event_count == 0);
    silent_delete = false;
    smp_bonds_load();
    assert(floss_smp_bond_delete(first.addr_type, &first.addr) == FLOSS_OK);
    assert(!s_bond_valid[0] && !flash_valid[0] && event_count == 1);

    memset(flash_valid, 0, sizeof flash_valid);
    smp_bonds_load();
    event_count = 0;
    smp_conn_t connection = {0};
    connection.handle = 7;
    connection.level = 4;
    connection.bond = -1;
    connection.peer_type = 1;
    connection.peer_addr.b[0] = 10;
    connection.p.sc = true;
    connection.p.bonding = true;
    connection.p.key_size = 16;
    fail_write = true;
    smp_pairing_complete(&connection);
    assert(event_count == 1 && last_event.type == FLOSS_SMP_EVT_PAIRING_COMPLETE);
    assert(!last_event.bonded && connection.bond == -1);
    fail_write = false;

    puts("PASS LE SMP bond save/delete durability, event, readback, reboot and full table");
    return 0;
}
