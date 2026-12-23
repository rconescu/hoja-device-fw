#include <assert.h>
#include "standby.h"

int main(void)
{
    assert(standby_sample(0, false, false, true, false) == STANDBY_NO_VIN);
    assert(standby_sample(0, true, true, true, false) == STANDBY_POWER);
    assert(standby_sample(0, true, false, true, false) == STANDBY_HOME_HELD);
    assert(standby_sample(0, true, false, false, false) == STANDBY_WAIT);
    assert(standby_sample(10, true, false, true, false) == STANDBY_WAIT);
    assert(standby_sample(20, true, false, false, true) == STANDBY_WAIT);
    assert(standby_sample(30, true, false, true, false) == STANDBY_WAIT);
    assert(standby_sample(40, true, false, true, true) == STANDBY_HOME);
    assert(standby_sample(40, true, true, true, true) == STANDBY_POWER);
    assert(standby_sample(40, false, false, true, true) == STANDBY_NO_VIN);
    assert(standby_sample(STANDBY_LIMIT_MS - 1, true, false, false, false) == STANDBY_WAIT);
    assert(standby_sample(STANDBY_LIMIT_MS, true, false, true, true) == STANDBY_TIMEOUT);
}
