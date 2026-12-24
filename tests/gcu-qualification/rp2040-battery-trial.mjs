/* Execute the compiled read-only standby trial with a modeled charger and ADC. */
import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { readFileSync } from 'node:fs';
import { resolve } from 'node:path';
import { pathToFileURL } from 'node:url';

const [modulePath, romPath, uf2, elf] = process.argv.slice(2);
const { RP2040 } = await import(pathToFileURL(resolve(modulePath)));
const { bootromB1 } = await import(pathToFileURL(resolve(romPath)));
const firmware = readFileSync(uf2);
const symbols = Object.fromEntries(execFileSync('arm-none-eabi-nm', [elf], { encoding: 'utf8' })
  .split('\n').filter(line => /^[0-9a-f]+ /i.test(line)).map(line => {
    const [address, , name] = line.trim().split(/\s+/);
    return [name, parseInt(address, 16)];
  }));

const cases = [
  { name: 'wired reference', key: 'r', samples: [4200, 4100, 4090], reason: 'battery-timeout' },
  { name: 'battery-only timeout', key: 'b', removeUSB: true, samples: [4200, 4100, 4090],
    event: { delay: 4100, vin: true, after: 3 }, reason: 'battery-timeout' },
  { name: 'battery-only HOME', key: 'b', removeUSB: true, samples: [4200, 4020],
    event: { delay: 50, home: true }, later: { delay: 900, vin: true }, reason: 'battery-home', versionReads: 1 },
  { name: 'USB returns during HOME radio start', key: 'b', removeUSB: true, samples: [4200, 4020],
    event: { delay: 50, home: true }, later: { delay: 250, vin: true },
    reason: 'battery-home-power-changed', versionReads: 1 },
  { name: 'early USB return', key: 'b', removeUSB: true, samples: [4200, 4010],
    event: { delay: 200, vin: true }, reason: 'battery-replug' },
  { name: 'battery Power', key: 'b', removeUSB: true, samples: [4200, 3990],
    event: { delay: 150, power: true }, reason: undefined },
  { name: 'USB was never removed', key: 'b', samples: [4200], reason: 'battery-source' },
  { name: 'no host arming', samples: [4200], reason: 'battery-not-armed' },
  { name: 'low admission voltage', key: 'r', samples: [3550], reason: 'battery-low' },
  { name: 'low voltage after unplug', key: 'b', removeUSB: true, samples: [4200, 3450], reason: undefined },
  { name: 'implausible voltage', key: 'r', samples: [4200, 4850], reason: 'battery-no-sample' },
  { name: 'lost second sample', key: 'r', samples: [4200, 4100, 0], reason: 'battery-no-sample' },
  { name: 'late second sample', key: 'r', samples: [4200, 4100, 4050], delayLastSample: 2200,
    reason: 'battery-no-sample' },
  { name: 'charger stops responding', key: 'b', removeUSB: true, samples: [4200, 4060],
    event: { delay: 100, chargerOnline: false }, reason: undefined },
];

for (const trial of cases) {
  const mcu = new RP2040();
  mcu.loadBootrom(bootromB1);
  mcu.flash.fill(0x5a);
  for (let offset = 0; offset < firmware.length; offset += 512) {
    const target = firmware.readUInt32LE(offset + 12) - 0x20000000;
    const length = firmware.readUInt32LE(offset + 16);
    assert.ok(target >= 0 && target + length <= mcu.sram.length);
    mcu.sram.set(firmware.subarray(offset + 32, offset + 32 + length), target);
  }
  const core = mcu.core[0];
  core.PC = 0x20000000;
  core.SP = 0x20042000;
  mcu.gpio[5].setInputValue(true);
  mcu.gpio[10].setInputValue(true);

  let vin = true, chargerOnline = true, cmdSent = false, reboot = false;
  let address = 0, cursor = 0, sampleCount = 0, versionReads = 0, reason;
  const events = [];
  const bus = mcu.i2c[1];
  bus.onStart = () => { cursor = 0; bus.completeStart(); };
  bus.onConnect = incoming => {
    address = incoming;
    bus.completeConnect(address === 0x6a ? chargerOnline :
      address === 0x76 && !mcu.gpio[26].outputEnable);
  };
  bus.onWriteByte = byte => {
    if (address === 0x6a) assert.ok(cursor === 0 && byte === 0, 'unexpected PMIC write');
    if (address === 0x76 && cursor === 0) {
      assert.equal(byte, 0xfd, 'unexpected radio request during diagnostic');
      ++versionReads;
    }
    ++cursor;
    bus.completeWrite(true);
  };
  bus.onReadByte = () => {
    if (address === 0x6a) bus.completeRead(vin ? 1 : 0);
    else bus.completeRead([0, 0xb0, 0x05][cursor++] ?? 0);
  };

  function readString(pointer) {
    const start = pointer - 0x20000000;
    return Buffer.from(mcu.sram.slice(start, mcu.sram.indexOf(0, start))).toString();
  }

  function returnValue(value) {
    core.registers[0] = value;
    core.PC = core.LR & ~1;
  }

  function schedule(event) {
    if (event) events.push({ ...event, due: mcu.clock.nanos + event.delay * 1e6 });
  }

  for (let step = 0; step < 12_000_000; ++step) {
    while (events.length && events[0].due <= mcu.clock.nanos) {
      const event = events.shift();
      if (event.vin !== undefined) vin = event.vin;
      if (event.chargerOnline !== undefined) chargerOnline = event.chargerOnline;
      if (event.home) mcu.gpio[10].setInputValue(false);
      if (event.power) mcu.gpio[5].setInputValue(false);
    }
    if (core.PC === symbols.watchdog_reboot) { reboot = true; break; }
    if (core.PC === symbols.stdio_usb_init) returnValue(1);
    else if (core.PC === symbols.stdio_usb_connected) returnValue(vin ? 1 : 0);
    else if (core.PC === symbols.__wrap_puts || core.PC === symbols.stdio_flush) returnValue(0);
    else if (core.PC === symbols.__wrap_printf) {
      if (readString(core.registers[0]).startsWith('GCU-STANDBY reason=')) {
        reason = readString(core.registers[1]);
        assert.equal(readString(core.registers[2]), trial.key === 'b' ? 'battery' : 'usb');
      }
      returnValue(0);
    } else if (core.PC === symbols.stdio_getchar_timeout_us) {
      const timeout = core.registers[0];
      if (reason) returnValue('q'.charCodeAt(0));
      else if (!cmdSent && trial.key) {
        cmdSent = true;
        if (trial.removeUSB) schedule({ delay: 100, vin: false });
        returnValue(trial.key.charCodeAt(0));
      } else {
        mcu.clock.tick(timeout * 1000);
        returnValue(-1);
      }
    } else if (core.PC === symbols.radio_probe) {
      assert.equal(core.registers[3], 0, 'standby must start only the ADC bridge');
      assert.equal(vin, sampleCount === 0 || trial.key !== 'b', 'voltage sample used the wrong power source');
      assert.ok(sampleCount < trial.samples.length, 'unexpected additional ADC sample');
      const voltage = trial.samples[sampleCount++];
      if (sampleCount === trial.samples.length && trial.delayLastSample)
        mcu.clock.tick(trial.delayLastSample * 1e6);
      returnValue(voltage);
      if (sampleCount === (trial.event?.after ?? 2)) {
        schedule(trial.event);
        schedule(trial.later);
      }
    }
    if (core.waiting && Number.isFinite(mcu.clock.nanosToNextAlarm)) {
      const untilEvent = events.length ? events[0].due - mcu.clock.nanos : Infinity;
      mcu.clock.tick(Math.min(mcu.clock.nanosToNextAlarm, untilEvent));
    } else mcu.step();
  }

  assert.ok(reboot, `${trial.name} did not return control to the application`);
  assert.equal(reason, trial.reason, trial.name);
  assert.equal(sampleCount, trial.samples.length, trial.name);
  assert.equal(versionReads, trial.versionReads ?? 0, trial.name);
  assert.ok(mcu.gpio[26].outputEnable, 'ESP32 should be in reset on exit');
  assert.ok(mcu.flash.every(byte => byte === 0x5a));
  console.log('PASS compiled battery trial', trial.name);
}
