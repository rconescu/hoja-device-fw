#ifdef NDEBUG
#undef NDEBUG
#endif
#include <assert.h>
#include <stdio.h>

#include "hoja.h"
#include "transport/transport.h"

void _transport_powercommand(uint8_t command);

static callback_t last_callback;
static unsigned deinit_count;
static unsigned critical_count;

void hoja_deinit(callback_t cb)
{
    last_callback = cb;
    ++deinit_count;
}

void hoja_shutdown(void) {}
void hoja_restart(void) {}
void sysmon_set_critical_shutdown(void) { ++critical_count; }

int main(void)
{
    _transport_powercommand(TP_POWERCOMMAND_REBOOT);
    assert(deinit_count == 1 && last_callback == hoja_restart);
    _transport_powercommand(TP_POWERCOMMAND_LOWPOWER);
    assert(critical_count == 1 && deinit_count == 1);
    _transport_powercommand(TP_POWERCOMMAND_SHUTDOWN);
    assert(deinit_count == 2 && last_callback == hoja_shutdown);
    puts("PASS production transport reset and critical-power dispatch");
    return 0;
}
