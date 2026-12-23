/* Runs the production scheduler against an identical deterministic workload. */
#include <assert.h>
#include <stdio.h>
#include <stdlib.h>
#include "utilities/tasks.h"

enum { COUNT = 12000, WARMUP = 120 };
static unsigned period, reads, reports, late, skipped, rounds;
static uint64_t now, due, event_at, sampled_at, previous, work_time;
static uint64_t latency[COUNT], jitter[COUNT];

uint64_t sys_hal_now_us(void) { ++reads; return now++; }
static void work(unsigned us) { work_time += us; now += us; }
static void acquire(uint64_t time)
{
    if (time >= event_at) sampled_at = event_at;
    work(108 + rounds % 7);
}
static void motion(uint64_t time) { (void)time; work(43 + rounds % 5); }
static void battery_rgb(uint64_t time) { (void)time; work(80 + rounds % 61); }
static void storage(uint64_t time) { (void)time; work(405 + rounds % 155); }
static void send(uint64_t time)
{
    work(4);
    if (time < due || !tasks_get_required_done()) return;

    const unsigned frame = reports++;
    if (frame >= WARMUP)
    {
        if (time >= due + period) ++late;
        skipped += (unsigned)((time - due) / period);
        latency[frame - WARMUP] = time - sampled_at;
        const uint64_t spacing = time - previous;
        jitter[frame - WARMUP] = spacing >= period ? spacing - period : period - spacing;
    }
    previous = time;
    due += period;
    event_at = due - period - ((reports * 251u + 37u) % period);
    tasks_mark_sent();
    if (period >= 8000) tasks_set_deadline(due);
    work(7);
}

static int ascending(const void *a, const void *b)
{
    uint64_t left = *(const uint64_t *)a, right = *(const uint64_t *)b;
    return (left > right) - (left < right);
}

static void distribution(const char *name, uint64_t *values)
{
    qsort(values, COUNT, sizeof(*values), ascending);
    printf("%s=%llu/%llu/%llu/%llu/%llu ", name, (unsigned long long)values[0],
           (unsigned long long)values[COUNT / 2], (unsigned long long)values[COUNT * 95 / 100],
           (unsigned long long)values[COUNT * 99 / 100], (unsigned long long)values[COUNT - 1]);
}

int main(int argc, char **argv)
{
    assert(argc == 2);
    period = strtoul(argv[1], NULL, 10);
    assert(period >= 1000 && period <= 10000);
    task_s acquisition = {.fn = acquire, .type_mask = TASK_TYPE_REQUIRED};
    task_s gyro = {.fn = motion, .type_mask = TASK_TYPE_MOTION, .motion_interval_us = 3000};
    task_s display = {.fn = battery_rgb, .type_mask = TASK_TYPE_OPTIONAL | TASK_TYPE_RECURRING,
                      .optional_interval_us = 11000};
    task_s flash = {.fn = storage, .type_mask = TASK_TYPE_OPTIONAL, .optional_interval_us = 16000};
    task_s report = {.fn = send, .type_mask = TASK_TYPE_RAPID};

    tasks_reset();
    tasks_register(&acquisition);
    tasks_register(&gyro);
    tasks_register(&display);
    tasks_register(&flash);
    tasks_register(&report);

    due = period;
    now = 1;
    unsigned next_frame = 0;
    while (reports < COUNT + WARMUP)
    {
        if (now >= (uint64_t)next_frame * period)
        {
            tasks_mark_frame_isr();
            ++next_frame;
        }
        tasks_run();
        ++rounds;
        assert(now < (uint64_t)period * (COUNT + WARMUP + 5u));
    }

    printf("window_us=%u reports=%u rate_hz=%.3f reads=%u reads_per_loop=%.3f fixture_work_pct=%.2f "
           "late_full_period=%u skipped_slots=%u ", period, COUNT, 1e6 * reports / now, reads,
           (double)reads / rounds, 100.0 * work_time / now, late, skipped);
    distribution("event_to_report_us", latency);
    distribution("spacing_jitter_us", jitter);
    puts("");
}
