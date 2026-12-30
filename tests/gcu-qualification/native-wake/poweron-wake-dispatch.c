#include <assert.h>
#include <stdbool.h>
#include "utilities/poweron_wake_dispatch.h"

int main(void)
{
    bool attempted = false;
    // Battery Auto preserves its initial legacy-console detection window.
    assert(!poweron_wake_dispatch_take(&attempted, false, false, false, 0));
    assert(!attempted);
    assert(poweron_wake_dispatch_take(&attempted, true, true, false, 0));
    assert(!poweron_wake_dispatch_take(&attempted, true, true, false, 0));

    attempted = false;
    // The policy has no face-button input; Auto and explicit Switch behave alike.
    assert(poweron_wake_dispatch_take(&attempted, true, true, false, 0));

    attempted = false;
    assert(!poweron_wake_dispatch_take(&attempted, true, true, true, 0));
    assert(!poweron_wake_dispatch_take(&attempted, true, true, false, 1));
    assert(!poweron_wake_dispatch_take(&attempted, true, false, false, 0));
    assert(!poweron_wake_dispatch_take(&attempted, false, true, false, 0));
    assert(!attempted);
    return 0;
}
