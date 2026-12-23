/* Exercises exact application UF2s with an R4K board stimulus on rp2350js. */
import assert from 'node:assert/strict';
import { resolve } from 'node:path';
import { pathToFileURL } from 'node:url';

const [modulePath, mode, ...images] = process.argv.slice(2);
const { RP2040 } = await import(pathToFileURL(resolve(modulePath)));
const setup = (type, request, value, length) =>
  Uint8Array.of(type, request, value & 255, value >> 8, 0, 0, length & 255, length >> 8);

for (const image of images) {
  const mcu = new RP2040();
  mcu.loadFirmware(resolve(image));
  for (const pin of [5, 10, 11, 12]) mcu.gpio[pin].setInputValue(true);
  const held = { switch: [17, 12], xinput: [16, 12], gamecube: [15, 12], sinput: [13, 10] }[mode];
  if (held) {
    const [rowPin, columnPin] = held;
    const row = mcu.gpio[rowPin];
    row.addListener(() => mcu.gpio[columnPin].setInputValue(!row.outputEnable || !!row.value));
  }

  // Charger fixture reports usable USB input power. No ESP32 or IMU is joined
  // to this board model. Respond only on the actual charger's I2C address.
  const charger = new Uint8Array(16);
  charger[0] = 1;
  let register = 0, selectRegister = true;
  const bus = mcu.i2c[1];
  bus.onStart = restart => {
    if (!restart) selectRegister = true;
    bus.completeStart();
  };
  bus.onConnect = address => bus.completeConnect(address === 0x6a);
  bus.onWriteByte = byte => {
    if (selectRegister) {
      register = byte;
      selectRegister = false;
    } else {
      charger[register++] = byte;
    }
    bus.completeWrite(true);
  };
  bus.onReadByte = () => bus.completeRead(charger[register++] ?? 0xff);

  // The model latches PWM DREQ high, but the LRA DMA ring is paced by
  // one request per wrap. Consume each request instead of running the
  // full 0xffffffff-transfer ring in a single simulated clock tick.
  for (const channel of mcu.dma.channels) {
    const transfer = channel.fire.bind(channel);
    channel.fire = () => {
      if (channel.treqValue >= 24 && channel.treqValue <= 31)
        mcu.dma.clearDREQ(channel.treqValue);
      transfer();
    };
  }
  const usb = mcu.usbCtrl;
  let step = 0, descriptor, configuration, expected = 0;
  const received = [];
  let setupDone = false, outReady = false, deviceInfoDone = false;
  const deviceInfo = [];
  let detectedNanos, resetAt, pendingSetup, setupAfter = 0;
  const sendNext = (packet, delay = 60_000) => {
    pendingSetup = packet;
    setupAfter = mcu.clock.nanos + delay;
  };
  const transfers = [];
  usb.onUSBEnabled = () => {
    detectedNanos ??= mcu.clock.nanos;
  };
  usb.onResetReceived = () => {
    if (resetAt !== undefined && mcu.clock.nanos >= resetAt + 9_990_000 && step === 0)
      sendNext(setup(0, 5, 1, 0));
  };
  usb.onEndpointRead = (endpoint, length) => {
    if (endpoint === 0 && length === 0) usb.endpointReadDone(0, new Uint8Array(0), 0);
    if (endpoint === 2) outReady = true;
  };
  usb.onEndpointWrite = (endpoint, buffer, length) => {
    if (endpoint !== 0) {
      transfers.push({ endpoint, length, id: buffer[0] });
      if (mode === 'default' && endpoint === 2 && length >= 4 && buffer[0] === 3 && buffer[1] === 0) {
        if (buffer[3] === 255) deviceInfoDone = true;
        else deviceInfo.push(...buffer.slice(4, 4 + buffer[2]));
      }
      return;
    }
    if (step === 0 && length === 0) {
      step = 1;
      sendNext(setup(0x80, 6, 0x0100, mode === 'gamecube' ? 8 : 18));
    } else if (step === 1 && length === 8) {
      sendNext(setup(0x80, 6, 0x0100, 18));
    } else if (step === 1 && length === 18) {
      descriptor = buffer.slice(0, length);
      step = 2;
      sendNext(setup(0x80, 6, 0x0200, 9));
    } else if (step === 2 && length === 9) {
      expected = buffer[2] | buffer[3] << 8;
      step = 3;
      sendNext(setup(0x80, 6, 0x0200, expected));
    } else if (step === 3) {
      received.push(...buffer.slice(0, length));
      if (received.length === expected) {
        configuration = received;
        step = 4;
        sendNext(setup(0, 9, 1, 0));
      }
    } else if (step === 4 && length === 0) {
      setupDone = true;
    }
  };

  for (let i = 0; i < 80_000_000 && !setupDone; i++) {
    if ((i & 511) === 0 && detectedNanos !== undefined) {
      if (resetAt === undefined && mcu.clock.nanos > detectedNanos + 5_000_000) {
        resetAt = mcu.clock.nanos;
        usb.resetDevice();
      }
      if (pendingSetup && mcu.clock.nanos >= setupAfter) {
        usb.sendSetupPacket(pendingSetup);
        pendingSetup = undefined;
      }
    }
    mcu.step();
  }
  assert.ok(setupDone, `USB control sequence stopped at stage ${step} on ${image}`);
  assert.equal((descriptor[0] << 8) | descriptor[1], 0x1201);
  assert.equal(configuration[1], 2);
  assert.equal(configuration.length, expected);

  if (mode === 'default') {
    assert.ok(outReady, 'WebUSB OUT endpoint did not arm after SET_CONFIGURATION');
    usb.endpointReadDone(2, Uint8Array.of(3, 0), 2);
    for (let i = 0; i < 12_000_000 && !deviceInfoDone; i++) mcu.step();
    assert.ok(deviceInfoDone && deviceInfo.length >= 708, 'Target WebUSB static device block incomplete');
  }
  const id = at => (descriptor[at] | descriptor[at + 1] << 8).toString(16).padStart(4, '0');
  const expectedIds = { switch: '057e:2009', gamecube: '057e:2073', xinput: '045e:028e', sinput: '2e8a:10c6' };
  if (expectedIds[mode]) assert.equal(id(8) + ':' + id(10), expectedIds[mode]);
  const version = deviceInfoDone ? new DataView(Uint8Array.from(deviceInfo).buffer).getUint32(704, true) : null;
  console.log(JSON.stringify({ image, mode, identity: id(8) + ':' + id(10), version,
    deviceClass: descriptor[4], interfaces: configuration[4],
    deviceBytes: Array.from(descriptor), configBytes: configuration, configured: setupDone,
    usbStartsMs: detectedNanos / 1e6, transfers: transfers.slice(0, 10) }));
}
