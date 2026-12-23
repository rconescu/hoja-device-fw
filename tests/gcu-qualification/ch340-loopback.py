#!/usr/bin/env python3
"""Put the real CH340 recovery transport between esptool and emulated ESP ROM."""

import socket
import sys
from types import SimpleNamespace
from unittest.mock import patch

import esptool
import serial
from usb.core import USBTimeoutError

tools, port, *arguments = sys.argv[1:]
sys.path.insert(0, tools)
from ch340 import protocol_ch340

CONTROL = [(0xA1, 0, 0), (0x9A, 0x1312, 0xCC83),
           (0x9A, 0x0F2C, 7), (0x9A, 0x2727, 0)]


class Device:
    def __init__(self):
        self.link = socket.create_connection(("127.0.0.1", int(port)), 5)
        self.controls = []

    def get_active_configuration(self):
        class Interface(list):
            bInterfaceNumber = 0
        return {(0, 0): Interface([
            SimpleNamespace(bEndpointAddress=0x82, bmAttributes=2),
            SimpleNamespace(bEndpointAddress=0x02, bmAttributes=2),
        ])}

    def ctrl_transfer(self, direction, request, value, index, data, timeout):
        assert direction == 0x40 and data == b"" and timeout > 0
        self.controls.append((request, value, index))
        assert self.controls == CONTROL[:len(self.controls)]

    def read(self, endpoint, size, timeout):
        assert endpoint == 0x82 and self.controls == CONTROL
        self.link.settimeout(timeout / 1000)
        try:
            return self.link.recv(size)
        except TimeoutError as error:
            raise USBTimeoutError("Simulated CH340 read timed out") from error

    def write(self, endpoint, packet, timeout):
        assert endpoint == 0x02 and len(packet) <= 32 and self.controls == CONTROL
        self.link.settimeout(timeout / 1000)
        self.link.sendall(packet)
        return len(packet)


with patch.object(protocol_ch340, "devices", lambda: [Device()]), \
        patch.object(protocol_ch340.usb.util, "claim_interface"), \
        patch.object(protocol_ch340.usb.util, "dispose_resources", lambda usb: usb.link.close()):
    serial.protocol_handler_packages.append("ch340")
    esptool.main(["--port", "ch340://", *arguments])
