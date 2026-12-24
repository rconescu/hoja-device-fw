/* Run the packaged SRAM binary with modeled GPIO, power and radio. CDC is a fixture. */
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

for (const scenario of ['home', 'radio-stop-timeout', 'home-held', 'power', 'no-vin', 'timeout']) {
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
  mcu.gpio[10].setInputValue(scenario !== 'home-held');
  const bus = mcu.i2c[1];
  const pressHome = scenario === 'home' || scenario === 'radio-stop-timeout';
  const stopDelayNs = scenario === 'radio-stop-timeout' ? 10_000_000 : 120_000;
  let address = 0, i = 0, standbyAt, event, result, reachedReboot;
  let lastRadioByteAt, radioHeldInResetAt;
  let radioRequests = 0, seenLowPower = false, reconfiguredAfterRadio = false;
  const readRegister = bus.readUint32.bind(bus);
  bus.readUint32 = (offset) => {
    const value = readRegister(offset);
    // Hardware can deliver the final RX byte before the STOP finishes.
    if (offset === 0x70 && lastRadioByteAt !== undefined &&
        mcu.clock.nanos - lastRadioByteAt < stopDelayNs) {
      return value | 0x20; // IC_STATUS.MST_ACTIVITY
    }
    return value;
  };
  const writeRegister = bus.writeUint32.bind(bus);
  bus.writeUint32 = (offset, value) => {
    if (offset === 0 && radioHeldInResetAt !== undefined) reconfiguredAfterRadio = true; // IC_CON
    writeRegister(offset, value);
  };
  bus.onStart = () => { i = 0; bus.completeStart(); };
  bus.onConnect = incoming => {
    address = incoming;
    if (address === 0x6a && radioHeldInResetAt !== undefined) {
      assert.ok(reconfiguredAfterRadio, 'PMIC sampling must follow I2C reinitialization after radio reset');
    }
    bus.completeConnect(address === 0x6a || (address === 0x76 && !mcu.gpio[26].outputEnable));
  };
  bus.onWriteByte = byte => {
    if (address === 0x6a) {
      assert.equal(i, 0, 'unexpected write into the PMIC');
      assert.equal(byte, 0, 'only the status register should be selected');
    }
    if (address === 0x76 && i === 0) {
      assert.equal(byte, 0xfd, 'only the normal radio version query may be sent');
      ++radioRequests;
    }
    ++i;
    bus.completeWrite(true);
  };
  bus.onReadByte = () => {
    const ms = mcu.clock.nanos / 1e6;
    if (address === 0x6a) {
      standbyAt ??= ms;
      seenLowPower ||= mcu.clkSys === 12_000_000 &&
        (mcu.readUint32(0x40028004) & 0x29) === 0x29 && (mcu.readUint32(0x4002c004) & 0x29) === 0x29;
      bus.completeRead(scenario === 'no-vin' && ms - standbyAt >= 70 ? 0 : 1);
    } else {
      bus.completeRead([0, 0xb0, 0x05][i++] ?? 0);
      if (i === 24) lastRadioByteAt = mcu.clock.nanos;
    }
  };

  function getString(pointer) {
    const start = pointer - 0x20000000;
    return Buffer.from(mcu.sram.slice(start, mcu.sram.indexOf(0, start))).toString();
  }

  for (let step = 0; step < 10_000_000; ++step) {
    if (!event && standbyAt !== undefined && mcu.clock.nanos / 1e6 - standbyAt >= 65) {
      if (pressHome) mcu.gpio[10].setInputValue(false);
      if (scenario === 'power') mcu.gpio[5].setInputValue(false);
      event = true;
    }
    if (lastRadioByteAt !== undefined && radioHeldInResetAt === undefined && mcu.gpio[26].outputEnable)
      radioHeldInResetAt = mcu.clock.nanos;
    if (core.PC === symbols.watchdog_reboot) { reachedReboot = true; break; }
    if (core.PC === symbols.stdio_usb_init || core.PC === symbols.stdio_usb_connected) {
      core.registers[0] = 1;
      core.PC = core.LR & ~1;
    } else if (core.PC === symbols.__wrap_printf) {
      assert.match(getString(core.registers[0]), /^GCU-STANDBY reason=/);
      result = { reason: getString(core.registers[1]), ms: core.registers[2], radio: core.registers[3] };
      core.PC = core.LR & ~1;
    } else if (core.PC === symbols.stdio_getchar_timeout_us) {
      core.registers[0] = 'q'.charCodeAt(0);
      core.PC = core.LR & ~1;
    }
    if (core.waiting && Number.isFinite(mcu.clock.nanosToNextAlarm))
      mcu.clock.tick(mcu.clock.nanosToNextAlarm);
    else mcu.step();
  }
  assert.ok(seenLowPower, 'did not reach the reduced-clock state');
  assert.ok(reachedReboot, `${scenario} did not reach reboot at PC ${core.PC.toString(16)} ` +
    `time ${mcu.clock.nanos / 1e6} ms result ${JSON.stringify(result)}`);
  if (scenario === 'no-vin') assert.equal(result, undefined);
  else assert.equal(result?.reason, pressHome ? 'home' : scenario);
  assert.equal(radioRequests, pressHome ? 1 : 0);
  if (scenario === 'home') assert.equal(result.radio, 0xb005);
  if (scenario === 'radio-stop-timeout') assert.equal(result.radio, 0);
  if (pressHome) {
    const expectedWait = Math.min(stopDelayNs, 2_000_000);
    assert.ok(radioHeldInResetAt - lastRadioByteAt >= expectedWait,
      'radio reset must follow completion or timeout of the I2C STOP');
  }
  if (scenario === 'timeout') assert.ok(result.ms >= 20_000 && result.ms < 20_020);
  assert.ok(mcu.flash.every(byte => byte === 0x5a));
  console.log('PASS compiled SRAM standby', scenario, result ?? 'return without USB', 'flash unchanged');
}
