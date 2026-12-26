#include <assert.h>
#include <stdint.h>

#include "secure_session.h"

int main(void)
{
    gcu_secure_session_t s = {0};
    assert(!gcu_secure_session_open(&s, 7, 100, true, false));
    assert(!gcu_secure_session_open(&s, 7, 100, false, true));
    assert(gcu_secure_session_open(&s, 7, 100, false, false));
    assert(!gcu_secure_session_open(&s, 8, 101, false, false));
    assert(!gcu_secure_session_write_allowed(&s, 8, 4, 102, false, false));
    assert(s.active);
    assert(!gcu_secure_session_write_allowed(&s, 7, 2, 102, false, false));
    assert(!s.active);

    assert(gcu_secure_session_open(&s, 7, 200, false, false));
    gcu_secure_session_security(&s, 8, 4);
    assert(!gcu_secure_session_write_allowed(&s, 7, 4, 201, false, false));
    assert(!s.active);
    assert(gcu_secure_session_open(&s, 7, 300, false, false));
    gcu_secure_session_security(&s, 7, 4);
    assert(gcu_secure_session_write_allowed(&s, 7, 4, 301, false, false));
    assert(!gcu_secure_session_write_allowed(&s, 7, 3, 302, false, false));
    assert(!s.active);

    assert(gcu_secure_session_open(&s, 7, 400, false, false));
    gcu_secure_session_security(&s, 7, 4);
    assert(!gcu_secure_session_write_allowed(&s, 7, 4, 400 + GCU_SECURE_SESSION_US,
                                             false, false));
    assert(gcu_secure_session_open(&s, 7, 500, false, false));
    gcu_secure_session_security(&s, 7, 4);
    assert(!gcu_secure_session_write_allowed(&s, 7, 4, 499, false, false));
    assert(gcu_secure_session_open(&s, 7, 600, false, false));
    gcu_secure_session_security(&s, 7, 4);
    assert(!gcu_secure_session_write_allowed(&s, 7, 4, 601, true, false));
    assert(gcu_secure_session_open(&s, 7, 700, false, false));
    gcu_secure_session_security(&s, 7, 4);
    assert(!gcu_secure_session_write_allowed(&s, 7, 4, 701, false, true));
    assert(gcu_secure_session_open(&s, 7, 800, false, false));
    gcu_secure_session_security(&s, 7, 4);
    gcu_secure_session_disconnected(&s, 8);
    assert(s.active);
    gcu_secure_session_disconnected(&s, 7);
    assert(!s.active);
    assert(!gcu_secure_session_write_allowed(&s, 7, 4, 801, false, false));
    assert(gcu_secure_session_open(&s, 7, 900, false, false));
    gcu_secure_session_tick(&s, 900 + GCU_SECURE_SESSION_US - 1, false, false);
    assert(s.active);
    gcu_secure_session_tick(&s, 900 + GCU_SECURE_SESSION_US, false, false);
    assert(!s.active);
    return 0;
}
