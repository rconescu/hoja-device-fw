#!/usr/bin/env python3
"""Run bundled esptool with CH340 DTR/RTS reset, for closed-case ESP32 ROM access.

The recovery kit's existing CH340 transport deliberately leaves these signals
alone for the manual SW16 route. This wrapper adds modem control only for the
separate, software-entered ALTFLASH route. It does not write flash by itself.
"""

from pathlib import Path
import sys


def modem_value(dtr, rts):
    # Linux ch341: DTR bit 5, RTS bit 6, CH341_REQ_MODEM_CTRL = 0xA4;
    # the USB request value is the inverse of the asserted modem bits.
    return (~((0x20 if dtr else 0) | (0x40 if rts else 0))) & 0xff


def auto_serial_class(ch340):
    class AutoResetSerial(ch340.Serial):
        def _modem(self):
            self.device.ctrl_transfer(0x40, 0xA4,
                                      modem_value(self._dtr_state, self._rts_state),
                                      0, b'', timeout=1000)

        def _update_dtr_state(self):
            self._modem()

        def _update_rts_state(self):
            self._modem()

        def close(self):
            if self.is_open:
                self._dtr_state = False
                self._rts_state = False
                self._modem()
            super().close()

    return AutoResetSerial


def main():
    if len(sys.argv) < 3:
        raise ValueError('Expected the verified recovery kit path and esptool arguments')
    kit = Path(sys.argv[1]).resolve()
    if kit.is_symlink() or not (kit / 'tools/ch340/protocol_ch340.py').is_file():
        raise ValueError('Verified recovery-kit CH340 transport is missing')
    sys.path.insert(0, str(kit / 'tools'))
    import ch340.protocol_ch340 as ch340
    import esptool
    from esptool import loader
    import serial

    ch340.Serial = auto_serial_class(ch340)

    # esptool's UnixTightReset normally uses ioctl(fileno), which a direct
    # libusb URL does not have. Send the same two-line change in one CH340
    # control request instead; ClassicReset remains its later fallback.
    class CH340TightReset(loader.UnixTightReset):
        def _setDTRandRTS(self, dtr=False, rts=False):
            self.port._dtr_state = bool(dtr)
            self.port._rts_state = bool(rts)
            self.port._modem()

    loader.UnixTightReset = CH340TightReset
    serial.protocol_handler_packages.append('ch340')
    sys.argv = [sys.argv[0], *sys.argv[2:]]
    esptool._main()


if __name__ == '__main__':
    main()
