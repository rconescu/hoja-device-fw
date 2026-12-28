/* Reproduce an ISR report arriving while the scheduler resets its cycle. */
#include <assert.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>

#include "utilities/tasks.h"

static uint64_t now_us;
static unsigned clock_reads;
static unsigned required_runs;
static int inject_during_reset;

uint64_t sys_hal_now_us(void)
{
    ++clock_reads;
    if (inject_during_reset && clock_reads == 2)
        tasks_mark_sent_isr();
    return ++now_us;
}

static void required_input(uint64_t timestamp)
{
    (void)timestamp;
    ++required_runs;
}

int main(int argc, char **argv)
{
    assert(argc == 2);
    const int expect_preserved = atoi(argv[1]);
    assert(expect_preserved == 0 || expect_preserved == 1);
    task_s input = {.fn = required_input, .type_mask = TASK_TYPE_REQUIRED};
    tasks_reset();
    tasks_register(&input);

    // Prime the scheduler so the next clock read does not initialize its
    // empty cycle before it sees the first report signal.
    tasks_run();
    assert(required_runs == 1);
    required_runs = 0;
    clock_reads = 0;

    tasks_mark_sent_isr();
    inject_during_reset = 1;
    tasks_run();
    inject_during_reset = 0;
    assert(required_runs == 1);
    assert(tasks_sent_count() == 2);

    tasks_run();
    assert(required_runs == (unsigned)(expect_preserved ? 2 : 1));
    printf("report signal during reset: %s\n",
           expect_preserved ? "preserved" : "lost by old source");
    return 0;
}
