#!/usr/bin/env python3
"""Put the real CH340 recovery transport between esptool and emulated ESP ROM."""

import socket
import runpy
import subprocess
import sys
from pathlib import Path
from types import SimpleNamespace
from unittest.mock import patch

import esptool
import serial
from usb.core import USBError, USBTimeoutError

tools, port, *arguments = sys.argv[1:]
sys.path.insert(0, tools)
from ch340 import protocol_ch340

CONTROL = [(0xA1, 0, 0), (0x9A, 0x1312, 0xCC83),
           (0x9A, 0x0F2C, 7), (0x9A, 0x2727, 0)]


class Device:
    bNumConfigurations = 1

    def __init__(self):
        self.link = socket.create_connection(("127.0.0.1", int(port)), 5)
        self.controls = []
        self.modem = []
        self.configured = False

    def __getitem__(self, index):
        assert index == 0
        return SimpleNamespace(bConfigurationValue=1)

    def set_configuration(self, value):
        assert value == 1 and not self.configured
        self.configured = True

    def get_active_configuration(self):
        if not self.configured:
            raise USBError("Configuration not set")
        class Interface(list):
            bInterfaceNumber = 0
        return {(0, 0): Interface([
            SimpleNamespace(bEndpointAddress=0x82, bmAttributes=2),
            SimpleNamespace(bEndpointAddress=0x02, bmAttributes=2),
        ])}

    def ctrl_transfer(self, direction, request, value, index, data, timeout):
        assert direction == 0x40 and data == b"" and timeout > 0
        if len(self.controls) < len(CONTROL):
            self.controls.append((request, value, index))
            assert self.controls == CONTROL[:len(self.controls)]
        else:
            assert arguments and arguments[0] == "--auto-entry"
            assert (request, index) == (0xA4, 0)
            assert value in (0xff, 0xdf, 0xbf, 0x9f)
            self.modem.append(value)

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


if arguments and arguments[0] == "--kit-recovery":
    # Run the shipped CLI and intercept its one subprocess boundary. The child
    # also runs the shipped entry point, with only USB bulk/control simulated.
    import recover

    _, operation = arguments
    assert operation in ("--probe", "--write")
    real_run = subprocess.run
    wrapper = str(Path(tools) / "esp_usb.py")

    def run(command, **kwargs):
        assert command[:5] == [sys.executable, "-E", "-s", "-B", wrapper]
        assert command[command.index("--port") + 1] == "ch340://"
        return real_run([sys.executable, "-E", "-s", "-B", __file__, tools, port,
                         "--kit-entry", *command[5:]], **kwargs)

    sys.argv = [str(Path(tools) / "recover.py"), "radio", "original", "usb", operation]
    with patch.object(recover.subprocess, "run", side_effect=run):
        recover.main()
else:
    opened = []

    def one_device():
        device = Device()
        opened.append(device)
        return [device]

    with patch.object(protocol_ch340, "devices", one_device), \
            patch.object(protocol_ch340.usb.util, "claim_interface"), \
            patch.object(protocol_ch340.usb.util, "dispose_resources", lambda usb: usb.link.close()):
        if arguments and arguments[0] == "--auto-entry":
            _, wrapper, *options = arguments
            sys.argv = [wrapper, str(Path(tools).parent), *options]
            runpy.run_path(wrapper, run_name="__main__")
            modem_count = sum(len(device.modem) for device in opened)
            assert modem_count >= 3
            print(f"auto modem controls: {modem_count}")
        elif arguments and arguments[0] == "--kit-entry":
            wrapper = str(Path(tools) / "esp_usb.py")
            sys.argv = [wrapper, *arguments[1:]]
            runpy.run_path(wrapper, run_name="__main__")
        else:
            serial.protocol_handler_packages.append("ch340")
            esptool.main(["--port", "ch340://", *arguments])
