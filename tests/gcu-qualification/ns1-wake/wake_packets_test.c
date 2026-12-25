#ifdef NDEBUG
#undef NDEBUG
#endif
#include <assert.h>
#include <stdio.h>
#include <string.h>
#include "wake_packets.h"

int main(void)
{
    // Published address/wake-code vectors exercise both LAP Barker selections.
    assert(ns1_wake_word(0x555555) == 0x79F98210u);
    assert(ns1_wake_word(0xAAAAAA) == 0xFAD69689u);
    assert(ns1_wake_word(0x903425) == 0x0CB13E3Fu);
    assert(ns1_wake_word(0x1A00EE) == 0xAF3BC02Du);
    assert(ns1_phase1_word(0x903425) ==
           ((0x0CB13E3Fu >> 10) | (0x0CB13E3Fu << 22)));
    assert(ns1_sync_word(0x1000000u) == 0 && ns1_wake_word(0x1000000u) == 0);

    const uint8_t host[6] = {0x25, 0x34, 0x90, 0x08, 0xf7, 0x54};
    uint8_t packet[17] = {0};
    packet[0] = 5;
    memcpy(packet + 1, host, 6);
    packet[13] = 0x34; packet[14] = 0x12; packet[15] = 0x56; packet[16] = 0x1a;
    ns1_phase2_s decoded = {.lt_addr = 7, .remote_clock = 7};
    assert(ns1_parse_phase2(packet, sizeof(packet), host, &decoded));
    assert(decoded.lt_addr == 5 && decoded.remote_clock ==
           ((0x1a561234u & 0x1fffffffu) >> 2));
    packet[1] ^= 1;
    assert(!ns1_parse_phase2(packet, sizeof(packet), host, &decoded) && decoded.lt_addr == 5);
    packet[1] ^= 1;
    packet[0] = 0;
    assert(!ns1_parse_phase2(packet, sizeof(packet), host, &decoded));
    packet[0] = 5;
    assert(!ns1_parse_phase2(packet, sizeof(packet) - 1, host, &decoded));
    assert(!ns1_parse_phase2(NULL, sizeof(packet), host, &decoded));
    uint8_t phase3[12] = {0};
    const uint8_t own[6] = {1, 2, 3, 4, 5, 6};
    assert(ns1_make_phase3(own, phase3) && memcmp(phase3, own, 6) == 0);
    for (unsigned i = 6; i < sizeof(phase3); ++i)
        assert(phase3[i] == 0);
    puts("PASS isolated Switch 1 wake packet preparation");
    return 0;
}
