/* An overflowed task must not create an impossible report-readiness flag. */
#include <assert.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>

#include "utilities/tasks.h"

static uint64_t now_us;
static unsigned runs;

uint64_t sys_hal_now_us(void) { return ++now_us; }
static void counted(uint64_t at_us) { (void)at_us; ++runs; }

static void check_required(bool expected_ready)
{
    task_s tasks[9] = {0};
    tasks_reset();
    runs = 0;
    for (unsigned i = 0; i < 9; ++i) {
        tasks[i].fn = counted;
        tasks[i].type_mask = TASK_TYPE_REQUIRED;
        tasks_register(&tasks[i]);
    }
    for (unsigned i = 0; i < 8; ++i) tasks_run();
    assert(runs == 8);
    assert(tasks_get_required_done() == expected_ready);
}

static void check_motion(bool expected_ready)
{
    task_s tasks[9] = {0};
    tasks_reset();
    runs = 0;
    for (unsigned i = 0; i < 9; ++i) {
        tasks[i].fn = counted;
        tasks[i].type_mask = TASK_TYPE_MOTION;
        tasks_register(&tasks[i]);
    }
    tasks_run();
    assert(runs == 8);
    assert(tasks_get_required_done() == expected_ready);
}

int main(int argc, char **argv)
{
    assert(argc == 2);
    const bool expected_ready = atoi(argv[1]) != 0;
    check_required(expected_ready);
    check_motion(expected_ready);
    puts(expected_ready ? "PASS overflow leaves report readiness attainable" :
                          "REPRO overflow blocks report readiness");
}
