"""Exercise the packaged parsers with recorded ABI shapes and synthetic input."""

import unittest
from unittest.mock import patch

from usb.core import USBError, USBTimeoutError

from calibration import read_block
import diagnose
import launch


class Device:
    def __init__(self, version, legacy=False):
        info = bytearray(802)
        name = b"GCU-R4K" if legacy else b"GCU 1"
        info[:len(name)] = name
        info[704:708] = version.to_bytes(4, "little")
        radio = bytearray(5 if legacy else 63)
        offset = 0 if legacy else 25
        radio[offset:offset+2] = (0xa02c if legacy else 0xb005).to_bytes(2, "little")
        slots = bytearray(360)
        slots[201:205] = b"Home"
        self.blocks = {0: info, 6: radio, 1: slots}

    def write(self, command):
        report, block = command
        blob = self.blocks[block]
        self.response = [bytes((report, block, len(chunk), index)) + chunk
                         for index, chunk in enumerate(blob[i:i+32] for i in range(0, len(blob), 32))]
        self.response.append(bytes((report, block, 0, 255)))

    def read(self):
        return self.response.pop(0)


class DiagnosticTest(unittest.TestCase):
    def test_identity_offsets(self):
        self.assertEqual(diagnose.metadata(Device(1798035900)),
                         dict(device="GCU 1", rp2040=1798035900, esp32="0xB005", home_slot=20))
        self.assertEqual(diagnose.metadata(Device(1752900969, True))["esp32"], "0xA02C")

    def test_candidate_install_version_readback(self):
        with patch.object(launch, "StockUSB") as transport:
            transport.return_value.__enter__.return_value = Device(1798035900)
            launch.candidate_status(1798035900)
            with self.assertRaisesRegex(ValueError, "RP2040|candidate"):
                launch.candidate_status(1798035901)
            altered = Device(1798035900)
            altered.blocks[6][25:27] = b"\x2c\xa0"
            transport.return_value.__enter__.return_value = altered
            with self.assertRaisesRegex(ValueError, "0xA02C"):
                launch.candidate_status(1798035900)

    def test_short_chunk_in_the_middle_stops_diagnostic(self):
        device = Device(1798035900)
        device.write = lambda _: setattr(device, "response", [b"\x01\x02\x01\x00\x13",
                                                               b"\x01\x02\x01\x01\x00"])
        with self.assertRaisesRegex(ValueError, "Unexpected chunk"):
            read_block(device, 1, 2)

    def test_stream_timing_bounds_and_timeout(self):
        class Stream:
            def __init__(self):
                self.reads = 0

            def write(self, command):
                self.command = command

            def read(self, timeout):
                self.reads += 1
                if self.reads == 2:
                    raise USBTimeoutError("simulated USB pause")
                data = bytearray(64)
                data[:3] = bytes((0xff, 1, 72))
                data[37] = 0x80 if self.reads == 3 else 0
                return data

        stream = Stream()
        with patch.object(diagnose.time, "monotonic_ns", side_effect=iter(range(0, 100_000_000, 1_000_000))):
            result = diagnose.sample(stream, 0.01, 20)
        self.assertEqual(stream.command, b"\x05\x00\xff")
        self.assertEqual(result["reports"], 4)
        self.assertEqual([edge["pressed"] for edge in result["home"]], [False, True, False])
        self.assertEqual(result["battery"], [(72, True, False)])
        self.assertEqual(result["host_interarrival_ms"]["max"], 3.0)
        self.assertEqual(result["read_timeouts"], 1)

    def test_disconnect_preserves_partial_evidence(self):
        report = bytes((0xff, 0, 60)) + bytes(61)
        with patch.object(diagnose.time, "monotonic_ns", side_effect=iter(range(0, 100_000_000, 1_000_000))):
            stream = Device(1798035900)
            with (patch.object(stream, "write"),
                  patch.object(stream, "read", side_effect=[report, USBError("disconnect")])):
                result = diagnose.sample(stream, 1, 20)
        self.assertEqual(result["reports"], 1)
        self.assertIn("disconnect", result["usb_error"])
