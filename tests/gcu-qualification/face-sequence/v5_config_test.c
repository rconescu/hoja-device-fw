#ifdef NDEBUG
#undef NDEBUG
#endif
#include <assert.h>
#include <stdatomic.h>
#include <stdio.h>
#include <string.h>
#include "hal/record_hal.h"
#include "input/face_sequence_config.h"
#include "input/face_sequence_runtime.h"
#include "input/face_sequence_v5.h"
#include "input/face_sequence_v5_config.h"
#include "utilities/crc32.h"

static uint8_t durable[MACRO_V5_MAX_BYTES];
static uint32_t durable_length;
static unsigned writes;
static bool fail_write;
static bool fail_after_write;
static atomic_uint generation = 1u;
static uint8_t response[64];
static uint16_t response_length;

webusb_session_s webusb_session_capture(void)
{
    return (webusb_session_s){NULL, atomic_load(&generation)};
}
bool webusb_session_current(webusb_session_s session)
{
    return session.sink == NULL && session.generation == atomic_load(&generation);
}
bool webusb_send_bulk_session(webusb_session_s session, const uint8_t *bytes,
                              uint16_t length)
{
    if (!webusb_session_current(session)) return false;
    assert(length <= sizeof(response));
    memcpy(response, bytes, length);
    response_length = length;
    return true;
}
const uint8_t *record_hal_find(uint16_t id, uint32_t *length)
{
    assert(id == RECORD_HAL_ID_FACE_SEQUENCE);
    if (length) *length = durable_length;
    return durable_length ? durable : NULL;
}
bool record_hal_write(uint16_t id, const record_hal_part_s *parts, uint8_t count)
{
    assert(id == RECORD_HAL_ID_FACE_SEQUENCE && count == 1);
    assert(parts[0].len <= sizeof(durable));
    ++writes;
    if (fail_write) return false; // Old whole sector survives an interrupted write.
    memcpy(durable, parts[0].data, parts[0].len);
    durable_length = parts[0].len;
    return !fail_after_write; // The write may finish before its result is lost.
}

static void put16(uint8_t *p, uint16_t n)
{
    p[0] = (uint8_t)n; p[1] = (uint8_t)(n >> 8);
}
static void put32(uint8_t *p, uint32_t n)
{
    put16(p, (uint16_t)n); put16(p + 2, (uint16_t)(n >> 16));
}
static uint32_t get32(const uint8_t *p)
{
    return (uint32_t)p[0] | (uint32_t)p[1] << 8 |
           (uint32_t)p[2] << 16 | (uint32_t)p[3] << 24;
}
static uint16_t get16(const uint8_t *p)
{
    return (uint16_t)p[0] | (uint16_t)p[1] << 8;
}
static void send(const uint8_t *request, uint32_t length)
{
    response_length = 0;
    face_sequence_config_command_session(request, length, webusb_session_capture());
}
static void ack(uint8_t op, uint8_t status, uint32_t token)
{
    assert(response_length == 9 && response[0] == 0xB5 && response[1] == 5 &&
           response[2] == op && response[3] == status && get32(response + 5) == token);
}
static void metadata(uint8_t status, uint16_t length, uint32_t crc)
{
    const uint8_t request[] = {0xB5, 5, 2};
    send(request, sizeof(request));
    assert(response_length == 10 && response[2] == 2 && response[3] == status &&
           get16(response + 4) == length && get32(response + 6) == crc);
}
static void begin(uint32_t token, uint16_t old_length, uint32_t old_crc,
                  uint16_t new_length, uint32_t new_crc, uint8_t status)
{
    uint8_t request[19] = {0xB5, 5, 4};
    put32(request + 3, token);
    put16(request + 7, old_length);
    put32(request + 9, old_crc);
    put16(request + 13, new_length);
    put32(request + 15, new_crc);
    send(request, sizeof(request));
    ack(4, status, token);
}
static void parts(uint32_t token, const uint8_t *bytes, uint16_t length)
{
    for (uint8_t index = 0; (uint32_t)index * 32u < length; ++index) {
        const uint32_t offset = (uint32_t)index * 32u;
        const uint8_t count = (uint8_t)(length - offset < 32u ? length - offset : 32u);
        uint8_t request[41] = {0xB5, 5, 5};
        put32(request + 3, token);
        request[7] = index;
        request[8] = count;
        memcpy(request + 9, bytes + offset, count);
        send(request, 9u + count);
        ack(5, 0, token);
        assert(response[4] == index + 1u);
    }
}
static void commit(uint32_t token, uint8_t status, bool queued)
{
    uint8_t request[7] = {0xB5, 5, 6};
    put32(request + 3, token);
    send(request, sizeof(request));
    if (queued) {
        assert(response_length == 0);
        assert(face_sequence_config_task());
    }
    ack(6, status, token);
}
static void cancel(uint32_t token)
{
    uint8_t request[7] = {0xB5, 5, 7};
    put32(request + 3, token);
    send(request, sizeof(request));
    ack(7, 0, token);
}
static uint16_t make_record(uint8_t bytes[MACRO_V5_MAX_BYTES])
{
    macro_v5_record_s value = {.count = 1};
    macro_v5_assignment_s *entry = &value.entries[0];
    entry->profile = 1;
    entry->mode = MACRO_V5_MODE_WII_NUNCHUK;
    entry->trigger_code = WII_CODE_A;
    entry->count = 1;
    for (unsigned i = 0; i < FACE_SEQUENCE_MAX_STEPS; ++i)
        entry->steps[i].analog_code = 0xff;
    entry->steps[0].digital_mask = UINT64_C(1) << WII_CODE_B;
    entry->steps[0].duration_ms = 100;
    macro_v5_mode_policy_s policy;
    macro_v5_default_policy(&policy);
    size_t length = 0;
    assert(macro_v5_encode(&value, &policy, bytes, MACRO_V5_MAX_BYTES, &length));
    return (uint16_t)length;
}

int main(void)
{
    face_sequence_runtime_init();
    metadata(2, 0, 0);
    uint8_t bytes[MACRO_V5_MAX_BYTES];
    const uint16_t length = make_record(bytes);
    const uint32_t crc = crc32_compute(bytes, length);
    // Shared wire fixture for the Swift V5 codec; catches policy/format drift.
    assert(length == 264 && crc == 0xEB268198u);

    begin(1, 0, 0, length, crc, 0);
    begin(2, 0, 0, length, crc, 2); // One staging owner.
    parts(1, bytes, length);
    commit(1, 0, true);
    assert(writes == 1 && durable_length == length && memcmp(durable, bytes, length) == 0);
    face_sequence_s old_editor[4] = {0};
    assert(!face_sequence_runtime_save(old_editor)); // No V4 suffix loss before reboot.
    metadata(0, length, crc);
    uint8_t recovered[MACRO_V5_MAX_BYTES] = {0};
    for (uint8_t part = 0; (uint32_t)part * 32u < length; ++part) {
        const uint8_t request[] = {0xB5, 5, 3, part};
        send(request, sizeof(request));
        assert(response_length >= 11 && response[3] == 0 && response[4] == part &&
               get32(response + 6) == crc);
        memcpy(recovered + (uint32_t)part * 32u, response + 10, response[5]);
    }
    assert(memcmp(recovered, bytes, length) == 0);

    begin(3, length, crc, length, crc, 0);
    parts(3, bytes, length);
    commit(3, 0, true);
    assert(writes == 1); // Identical record does not wear flash.
    begin(4, length, crc ^ 1u, length, crc, 3);

    begin(5, length, crc, length, crc ^ 1u, 0);
    parts(5, bytes, length);
    commit(5, 4, false); // Bad staged checksum.
    assert(writes == 1);

    uint8_t invalid[MACRO_V5_MAX_BYTES];
    memcpy(invalid, bytes, length);
    // First step's digital output mask starts four bytes into the assignment.
    invalid[MACRO_V5_HEADER_BYTES + 4] = 0;
    invalid[MACRO_V5_HEADER_BYTES + 5] = 0;
    invalid[MACRO_V5_HEADER_BYTES + 6] = 0;
    invalid[MACRO_V5_HEADER_BYTES + 7] = 0;
    invalid[MACRO_V5_HEADER_BYTES + 8] = 0;
    invalid[MACRO_V5_HEADER_BYTES + 9] = 0;
    invalid[MACRO_V5_HEADER_BYTES + 10] = 0;
    invalid[MACRO_V5_HEADER_BYTES + 11] = 0x80; // Reserved system bit.
    begin(6, length, crc, length, crc32_compute(invalid, length), 0);
    parts(6, invalid, length);
    commit(6, 1, false); // Complete CRC is not sufficient: policy validates.
    assert(writes == 1);

    begin(7, length, crc, length, crc, 0);
    parts(7, bytes, length);
    atomic_fetch_add(&generation, 1u); // Disconnect after staging.
    face_sequence_v5_config_tick();
    assert(!face_sequence_config_task() && writes == 1);
    begin(8, length, crc, length, crc, 0);
    cancel(8);

    begin(13, length, crc, length, crc, 0);
    for (unsigned tick = 0; tick <= 2000; ++tick)
        face_sequence_v5_config_tick();
    assert(!face_sequence_config_task() && writes == 1);
    begin(14, length, crc, length, crc, 0);
    cancel(14);

    bytes[MACRO_V5_HEADER_BYTES + 2] = WII_CODE_B;
    const uint32_t updated_crc = crc32_compute(bytes, length);
    begin(9, length, crc, length, updated_crc, 0);
    parts(9, bytes, length);
    fail_write = true;
    commit(9, 5, true);
    fail_write = false;
    assert(writes == 2 && crc32_compute(durable, durable_length) == crc);

    begin(10, length, crc, length, updated_crc, 0);
    parts(10, bytes, length);
    commit(10, 0, true);
    assert(writes == 3 && crc32_compute(durable, durable_length) == updated_crc);

    // An explicitly imported whole-record restore may replace legacy profile
    // sequences. Ordinary Mac edits reject this change before BEGIN.
    macro_v5_record_s restored_record;
    macro_v5_mode_policy_s policy;
    macro_v5_default_policy(&policy);
    assert(macro_v5_decode(bytes, length, &policy, &restored_record));
    restored_record.legacy[2].trigger_mask = 3;
    restored_record.legacy[2].count = 1;
    restored_record.legacy[2].steps[0].face_mask = 1;
    restored_record.legacy[2].steps[0].duration_ms = 100;
    uint8_t restored_bytes[MACRO_V5_MAX_BYTES];
    size_t restored_length = 0;
    assert(macro_v5_encode(&restored_record, &policy, restored_bytes,
                           sizeof(restored_bytes), &restored_length));
    assert(restored_length == length);
    const uint32_t restored_crc = crc32_compute(restored_bytes, restored_length);
    begin(15, length, updated_crc, (uint16_t)restored_length, restored_crc, 0);
    parts(15, restored_bytes, (uint16_t)restored_length);
    commit(15, 0, true);
    assert(writes == 4 && durable_length == restored_length &&
           memcmp(durable, restored_bytes, restored_length) == 0);

    memcpy(durable, bytes, 152);
    durable[4] = 4; // A legacy record before explicit migration.
    durable_length = 152;
    face_sequence_runtime_init();
    const uint32_t legacy_crc = crc32_compute(durable, durable_length);
    metadata(1, 152, legacy_crc);
    begin(12, 152, legacy_crc, length, updated_crc, 0);
    parts(12, bytes, length);
    fail_after_write = true;
    commit(12, 5, true);
    fail_after_write = false;
    assert(writes == 5 && durable_length == length);
    assert(!face_sequence_runtime_save(old_editor)); // Uncertain commit still protects V5.

    durable[4] = 0xFE; // Unknown future record version is protected.
    const uint8_t meta[] = {0xB5, 5, 2};
    send(meta, sizeof(meta));
    ack(2, 5, 0);
    begin(11, length, updated_crc, length, crc, 5);
    assert(writes == 5);
    puts("PASS V5 staged configuration, snapshot, session, checksum and rollback gates");
    return 0;
}
