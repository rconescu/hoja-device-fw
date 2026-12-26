/* Deterministic dispatch timing for the production task scheduler. The work
 * durations are fixtures; this does not model RP2040 flash or Bluetooth RF. */
#include <assert.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>

#include "utilities/tasks.h"
#include "utilities/profiles.h"

enum { SAMPLES = 1000, REPORT_PERIOD_US = 15000, REQUEST_PERIOD_US = 123000 };
static uint64_t clock_us = 1;
static uint64_t queued_at, next_request = 50000, next_frame = REPORT_PERIOD_US;
static uint64_t delays[SAMPLES];
static unsigned completed;
static bool queued;

uint64_t sys_hal_now_us(void) { return clock_us++; }
static void work(unsigned duration_us) { clock_us += duration_us; }
static void sample_inputs(uint64_t at_us) { (void)at_us; work(110); }
static void transport(uint64_t at_us) { (void)at_us; work(5); }
static void flash(uint64_t at_us) { (void)at_us; work(400); }
static void rgb(uint64_t at_us) { (void)at_us; work(100); }
static void sysmon(uint64_t at_us) { (void)at_us; work(40); }
static void idle(uint64_t at_us) { (void)at_us; work(10); }
static void macros(uint64_t at_us) { (void)at_us; work(25); }
static void profile(uint64_t at_us)
{
    (void)at_us;
    work(120);
    if (queued && completed < SAMPLES)
    {
        delays[completed++] = clock_us - queued_at;
        queued = false;
    }
}

static int ascending(const void *a, const void *b)
{
    const uint64_t left = *(const uint64_t *)a, right = *(const uint64_t *)b;
    return (left > right) - (left < right);
}

int main(void)
{
    task_s input = {.fn = sample_inputs, .type_mask = TASK_TYPE_REQUIRED};
    task_s send = {.fn = transport, .type_mask = TASK_TYPE_RAPID};
    task_s storage = {.fn = flash, .optional_interval_us = 16000,
                      .type_mask = TASK_TYPE_OPTIONAL};
    task_s handoff = {.fn = profile, .optional_interval_us = PROFILES_TASK_INTERVAL_US,
                      .type_mask = TASK_TYPE_OPTIONAL | TASK_TYPE_SHUTDOWN};
    task_s lights = {.fn = rgb, .optional_interval_us = 11000,
                     .type_mask = TASK_TYPE_OPTIONAL | TASK_TYPE_RECURRING};
    task_s battery = {.fn = sysmon, .optional_interval_us = 16000,
                      .type_mask = TASK_TYPE_OPTIONAL};
    task_s power = {.fn = idle, .optional_interval_us = 10000,
                    .type_mask = TASK_TYPE_OPTIONAL};
    task_s sequence = {.fn = macros, .optional_interval_us = 8000,
                       .type_mask = TASK_TYPE_OPTIONAL | TASK_TYPE_RECURRING};
    tasks_reset();
    tasks_register(&input);
    tasks_register(&send);
    tasks_register(&storage);
    tasks_register(&handoff);
    tasks_register(&lights);
    tasks_register(&battery);
    tasks_register(&power);
    tasks_register(&sequence);

    while (completed < SAMPLES)
    {
        if (clock_us >= next_frame)
        {
            tasks_mark_frame_isr();
            next_frame += REPORT_PERIOD_US;
        }
        if (!queued && clock_us >= next_request && completed < SAMPLES)
        {
            queued = true;
            queued_at = clock_us;
            next_request += REQUEST_PERIOD_US;
        }
        tasks_set_deadline(next_frame);
        tasks_run();
        assert(clock_us < (uint64_t)(SAMPLES + 2) * REQUEST_PERIOD_US);
    }
    qsort(delays, SAMPLES, sizeof(delays[0]), ascending);
    printf("queue_to_profile_task_us min=%llu median=%llu p95=%llu p99=%llu max=%llu\n",
           (unsigned long long)delays[0],
           (unsigned long long)delays[SAMPLES / 2],
           (unsigned long long)delays[SAMPLES * 95 / 100],
           (unsigned long long)delays[SAMPLES * 99 / 100],
           (unsigned long long)delays[SAMPLES - 1]);
    assert(delays[SAMPLES - 1] < 50000u);
}
