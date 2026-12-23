#!/usr/bin/env python3
"""Run the bundled esptool with the recovery kit's CH340 URL handler."""

import esptool
import serial


if __name__ == "__main__":
    serial.protocol_handler_packages.append("ch340")
    esptool._main()
