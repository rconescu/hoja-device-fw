/* Host timing of the production RGB selector on one validated frame snapshot.
 * This measures CPU work on this Mac, not RP2040 input latency or LED current. */
#include <assert.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <time.h>

#include "devices/animations/rgb_rules.h"

enum { BLOCKS = 1000, FRAMES_PER_BLOCK = 100, GROUPS = 32 };
static uint64_t validated_ns[BLOCKS], snapshot_ns[BLOCKS];
static volatile uint32_t sink;

static uint64_t nanos(void)
{
    struct timespec t;
    assert(clock_gettime(CLOCK_MONOTONIC, &t) == 0);
    return (uint64_t)t.tv_sec * 1000000000ull + (uint64_t)t.tv_nsec;
}

static int ascending(const void *a, const void *b)
{
    const uint64_t left = *(const uint64_t *)a, right = *(const uint64_t *)b;
    return (left > right) - (left < right);
}

static void frame(const rgb_rules_s *rules, bool trusted)
{
    uint32_t checksum = 0;
    for (uint8_t group = 0; group < GROUPS; ++group)
    {
        uint32_t color = 0;
        bool selected = trusted ?
            rgb_rules_pick_snapshot(rules, RGB_RULE_CONTEXT_CONNECTED, 0, group, &color) :
            rgb_rules_pick(rules, RGB_RULE_CONTEXT_CONNECTED, 0, group, &color);
        if (selected)
            checksum += color + group;
    }
    sink += checksum;
}

static uint64_t block(const rgb_rules_s *rules, bool trusted)
{
    const uint64_t start = nanos();
    for (unsigned i = 0; i < FRAMES_PER_BLOCK; ++i)
        frame(rules, trusted);
    return (nanos() - start) / FRAMES_PER_BLOCK;
}

static void result(const char *name, uint64_t *times)
{
    qsort(times, BLOCKS, sizeof(times[0]), ascending);
    printf("%s frame_ns min=%llu median=%llu p95=%llu p99=%llu max=%llu\n", name,
           (unsigned long long)times[0], (unsigned long long)times[BLOCKS / 2],
           (unsigned long long)times[BLOCKS * 95 / 100],
           (unsigned long long)times[BLOCKS * 99 / 100],
           (unsigned long long)times[BLOCKS - 1]);
}

int main(void)
{
    rgb_rules_s rules = {.count = RGB_RULES_MAX};
    for (uint8_t i = 0; i < RGB_RULES_MAX; ++i)
    {
        rules.rules[i] = (rgb_rule_s){
            .when_all = RGB_RULE_CONTEXT_CONNECTED,
            .rgb = 0x102030u + i,
            .group = i ? i : RGB_RULE_ALL_GROUPS,
            .priority = i,
            .profile_mask = 1,
        };
    }
    assert(rgb_rules_valid(&rules));
    for (unsigned i = 0; i < 100; ++i)
    {
        frame(&rules, false);
        frame(&rules, true);
    }
    for (unsigned i = 0; i < BLOCKS; ++i)
    {
        if (i & 1u)
        {
            snapshot_ns[i] = block(&rules, true);
            validated_ns[i] = block(&rules, false);
        }
        else
        {
            validated_ns[i] = block(&rules, false);
            snapshot_ns[i] = block(&rules, true);
        }
    }
    result("validated", validated_ns);
    result("snapshot", snapshot_ns);
    printf("checksum=%u\n", sink);
}
