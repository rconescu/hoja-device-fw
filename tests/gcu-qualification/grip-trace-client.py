#!/usr/bin/env python3
"""Read-only diagnostic client packet and generation tests."""

import importlib.util
from pathlib import Path
import struct
import unittest

path = Path(__file__).resolve().parents[2] / "scripts/gcu-grip-trace.py"
spec = importlib.util.spec_from_file_location("gcu_grip_trace", path)
client = importlib.util.module_from_spec(spec)
spec.loader.exec_module(client)


def packet(page, sequence, rows):
    result = bytearray(64)
    result[:8] = bytes((0xB8, 1, page, len(rows))) + sequence.to_bytes(4, "little")
    for i, row in enumerate(rows):
        struct.pack_into("<IBBH", result, 8 + i * 8, *row)
    return bytes(result)


class FakeUSB:
    def __init__(self, pages):
        self.pages = iter(pages)
        self.writes = []

    def write(self, data):
        self.writes.append(data)

    def read(self):
        try:
            return next(self.pages)
        except StopIteration:
            raise TimeoutError('no more replies') from None


class GripClientTest(unittest.TestCase):
    def test_snapshot_and_read_only_requests(self):
        rows = [(11 + i, 4, 0x13, 0x42) for i in range(9)]
        usb = FakeUSB([packet(0, 9, rows[:7]), packet(1, 9, rows[7:]), packet(2, 9, [])])
        self.assertEqual(client.read_trace(usb), (9, rows))
        self.assertEqual(usb.writes, [b"\xb8\x00", b"\xb8\x01", b"\xb8\x02"])

    def test_retry_generation_change(self):
        rows = [(11, 1, 0, 0)]
        pages = [packet(0, 1, rows), packet(1, 2, []), packet(2, 2, []),
                 packet(0, 1, rows), packet(1, 1, []), packet(2, 1, [])]
        self.assertEqual(client.read_trace(FakeUSB(pages)), (1, rows))

    def test_live_input_and_stale_pages_do_not_hide_reply(self):
        rows = [(11, 10, 15, 0)]
        input_report = bytes((0xFF,)) + bytes(63)
        usb = FakeUSB([input_report, packet(0, 1, rows),
                       input_report, packet(0, 1, rows), packet(1, 1, []),
                       input_report, packet(2, 1, [])])
        self.assertEqual(client.read_trace(usb), (1, rows))

    def test_matching_malformed_reply_is_rejected(self):
        malformed = bytearray(packet(0, 1, [(11, 10, 15, 0)]))
        malformed[3] = 8
        with self.assertRaisesRegex(ValueError, 'Invalid diagnostic reply'):
            client.read_trace(FakeUSB([bytes((0xFF,)) + bytes(63), bytes(malformed)]))

    def test_channel_close_event(self):
        row = (123, 9, 0, 0x42)
        self.assertEqual(client.decode_page(packet(0, 1, [row]), 0), (1, [row]))

    def test_wake_stage_has_no_identity_payload(self):
        row = (123, 10, 14, 0xffff)
        self.assertEqual(client.decode_page(packet(0, 1, [row]), 0), (1, [row]))
        self.assertEqual(client.WAKE_STAGES[row[2]], "advertising enable failed")

    def test_corruption_and_missing_page(self):
        good = packet(0, 1, [(11, 1, 0, 0)])
        for bad in (good[:-1], bytes((0xB7,)) + good[1:],
                    good[:3] + bytes((8,)) + good[4:],
                    good[:8] + bytes((11, 0, 0, 0, 99, 0, 0, 0)) + good[16:]):
            with self.subTest(bad=bad):
                with self.assertRaises(ValueError):
                    client.decode_page(bad, 0)
        with self.assertRaises(ValueError):
            client.read_trace(FakeUSB([packet(0, 2, [(11, 1, 0, 0)]),
                                       packet(1, 2, []), packet(2, 2, [])]))


if __name__ == "__main__":
    unittest.main()
