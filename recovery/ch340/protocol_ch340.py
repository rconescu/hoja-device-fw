"""Fixed 115200 baud CH340 transport for the ESP32 ROM's manual boot mode.

Register initialization follows the vendor's published ch340-port.js. This
transport leaves modem-control signals alone because SW16 selects ROM mode.
"""

from pathlib import Path

from serial import PortNotOpenError, SerialBase, SerialException, Timeout
import usb.backend.libusb1
import usb.core
import usb.util

WCH_VENDOR = 0x1A86
WCH_PRODUCTS = (0x7522, 0x7523)


def usb_backend():
    library = Path(__file__).resolve().parents[1] / "libusb-1.0.0.dylib"
    backend = usb.backend.libusb1.get_backend(find_library=lambda _: str(library))
    if backend is None:
        raise SerialException("The bundled macOS USB library could not be loaded.")
    return backend


def devices():
    return [device for device in usb.core.find(find_all=True, idVendor=WCH_VENDOR,
                                               backend=usb_backend())
            if device.idProduct in WCH_PRODUCTS]


class Serial(SerialBase):
    def open(self):
        if self.port != "ch340://" or self.is_open:
            raise SerialException("Expected one closed GCU-R4K CH340 USB port.")
        found = devices()
        if len(found) != 1:
            raise SerialException("Connect only the GCU-R4K CH340 in ESP32 recovery mode.")
        self.device = found[0]
        try:
            try:
                configuration = self.device.get_active_configuration()
            except usb.core.USBError as error:
                if error.strerror != "Configuration not set" or self.device.bNumConfigurations != 1:
                    raise
                # PyUSB's rendered exception includes an errno prefix. Use
                # its original message and the device's configuration ID.
                self.device.set_configuration(self.device[0].bConfigurationValue)
                configuration = self.device.get_active_configuration()
            interface = configuration[(0, 0)]
            bulk = [ep for ep in interface if usb.util.endpoint_type(ep.bmAttributes) == usb.util.ENDPOINT_TYPE_BULK]
            inputs = [ep.bEndpointAddress for ep in bulk if usb.util.endpoint_direction(ep.bEndpointAddress) == usb.util.ENDPOINT_IN]
            outputs = [ep.bEndpointAddress for ep in bulk if usb.util.endpoint_direction(ep.bEndpointAddress) == usb.util.ENDPOINT_OUT]
            if len(inputs) != 1 or len(outputs) != 1:
                raise SerialException("The selected CH340 interface has unexpected bulk endpoints.")
            self.endpoint_in, = inputs
            self.endpoint_out, = outputs
            usb.util.claim_interface(self.device, interface.bInterfaceNumber)
            self._reconfigure_port()
            for request, value, index in ((0xA1, 0, 0), (0x9A, 0x1312, 0xCC83),
                                          (0x9A, 0x0F2C, 0x0007), (0x9A, 0x2727, 0)):
                self.device.ctrl_transfer(0x40, request, value, index, b"", timeout=1000)
            self.buffer = bytearray()
            self.is_open = True
        except (OSError, ValueError, KeyError):
            usb.util.dispose_resources(self.device)
            raise

    def close(self):
        if self.is_open:
            self.is_open = False
            usb.util.dispose_resources(self.device)

    def _reconfigure_port(self):
        if self.baudrate not in (9600, 115200) or (
                self.bytesize, self.parity, self.stopbits, self.rtscts, self.dsrdtr, self.xonxoff
        ) != (8, "N", 1, False, False, False):
            raise SerialException("Use 115200 baud with 8N1 and no flow control.")
        # esptool opens the port with pySerial's 9600 default before setting 115200.
        if self.is_open and self.baudrate != 115200:
            raise SerialException("This recovery transport only runs at 115200 baud.")

    @property
    def in_waiting(self):
        return len(self.buffer)

    def read(self, size=1):
        if not self.is_open:
            raise PortNotOpenError()
        deadline = Timeout(self.timeout)
        while len(self.buffer) < size:
            remaining = deadline.time_left()
            timeout = 1000 if remaining is None else max(1, int(remaining * 1000))
            try:
                self.buffer.extend(self.device.read(self.endpoint_in, 64, timeout=timeout))
            except usb.core.USBTimeoutError:
                if deadline.is_infinite:
                    continue
                break
            if deadline.expired():
                break
        result = bytes(self.buffer[:size])
        del self.buffer[:size]
        return result

    def write(self, data):
        if not self.is_open:
            raise PortNotOpenError()
        timeout = max(1, int((self.write_timeout or 5) * 1000))
        for offset in range(0, len(data), 32):
            packet = data[offset:offset + 32]
            if self.device.write(self.endpoint_out, packet, timeout=timeout) != len(packet):
                raise SerialException("The CH340 did not complete its USB write.")
        return len(data)

    def reset_input_buffer(self):
        self.buffer.clear()
        for _ in range(32):
            try:
                self.device.read(self.endpoint_in, 64, timeout=10)
            except usb.core.USBTimeoutError:
                break

    def reset_output_buffer(self):
        # USB writes above complete synchronously.
        pass
