#ifndef GCU_NS1_WAKE_PACKETS_H
#define GCU_NS1_WAKE_PACKETS_H

#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

// Offline protocol preparation only. No radio operations or pairing changes.
uint64_t ns1_sync_word(uint32_t lap);
uint32_t ns1_wake_word(uint32_t lap);
uint32_t ns1_phase1_word(uint32_t lap);

typedef struct {
    uint8_t lt_addr;
    uint32_t remote_clock;
} ns1_phase2_s;

// Accept only a response from the explicitly selected Classic host.
bool ns1_parse_phase2(const uint8_t *payload, size_t size,
                      const uint8_t host_bdaddr_le[6], ns1_phase2_s *out);

// Phase 3 identifies this controller; the caller supplies its own radio identity.
bool ns1_make_phase3(const uint8_t own_bdaddr_le[6], uint8_t out[12]);

#endif
