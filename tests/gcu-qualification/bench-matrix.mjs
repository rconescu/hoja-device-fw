/* Compare the exact Thumb input routines, with identical GPIO, ADC and timer boundaries. */
import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { resolve } from 'node:path';
import { pathToFileURL } from 'node:url';

const [modulePath, ...specs] = process.argv.slice(2);
const { RP2040 } = await import(pathToFileURL(resolve(modulePath)));
const buffer = 0x20030000;
const stop = 0x2002ff00;
const gpioRows = [18, 17, 16, 15, 14, 13];
const columns = [11, 12, 10];
const rowMask = gpioRows.reduce((mask, pin) => mask | (1 << pin), 0);

function load(spec) {
  const [uf2, elf] = spec.split(',');
  const mcu = new RP2040();
  mcu.loadFirmware(resolve(uf2));
  const symbols = Object.fromEntries(execFileSync('arm-none-eabi-nm', [elf], { encoding: 'utf8' })
    .split('\n').filter(line => /^[0-9a-f]+ /i.test(line)).map(line => {
      const [address, , name] = line.trim().split(/\s+/);
      return [name, parseInt(address, 16)];
    }));
  const core = mcu.core[0];
  return { mcu, symbols, core };
}

function compare(specs) {
  let reference;
  for (const spec of specs) {
    const { mcu, symbols, core } = load(spec);
    let pattern = 0;
    const read = mcu.readUint32.bind(mcu);
    mcu.readUint32 = address => {
      if (address !== 0xd0000004) return read(address);
      const row = gpioRows.findIndex(pin => !(mcu.sio.gpioValue & (1 << pin)));
      const value = columns.reduce((value, pin, bit) =>
        row >= 0 && pattern & (1 << (row * 3 + bit)) ? value & ~(1 << pin) : value, 0xffffffff);
      return pattern & (1 << 18) ? value & ~(1 << 5) : value;
    };
    const samples = [];
    const aggregate = [];
    const stubReturn = () => { core.PC = core.LR & ~1; };
    for (let i = 0; i < 4096; i++) {
      pattern = (Math.imul(i, 38791) >>> 0) & 0x7ffff;
      mcu.sio.gpioValue = rowMask;
      core.SP = 0x20042000;
      core.PC = symbols.cb_hoja_read_input;
      core.LR = stop | 1;
      core.registers[0] = buffer;
      mcu.sram.fill(0, buffer - 0x20000000, buffer - 0x20000000 + 192);
      const start = core.getCycles();
      let delays = 0, adc = 0;
      for (let step = 0; core.PC !== stop && step < 2000; step++) {
        if (core.PC === symbols.adc_hal_read) {
          const driver = core.registers[0];
          assert.ok(driver === symbols.trigger_driver_r || driver === symbols.trigger_driver_l);
          mcu.writeUint16(driver + 4, driver === symbols.trigger_driver_r ? 700 : 1234);
          core.registers[0] = 1;
          adc++;
          stubReturn();
        } else if (core.PC === symbols.sleep_us) {
          assert.equal(core.registers[0], 15);
          assert.equal(mcu.sio.gpioValue & rowMask, rowMask ^ (1 << gpioRows[delays]));
          delays++;
          stubReturn();
        } else core.executeInstruction();
      }
      assert.equal(core.PC, stop);
      assert.equal(delays, 6);
      assert.equal(adc, 2);
      assert.equal(mcu.sio.gpioValue & rowMask, rowMask);
      const result = mcu.sram.slice(buffer - 0x20000000, buffer - 0x20000000 + 192);
      aggregate.push(Buffer.from(result).toString('hex'));
      samples.push(core.getCycles() - start);
    }
    if (reference) assert.deepEqual(aggregate, reference);
    reference ??= aggregate;
    samples.sort((a, b) => a - b);
    console.log(spec.split(',')[0], 'scans', samples.length,
      'cycles min/p50/p95/p99/max', [0, .50, .95, .99, 1].map(x =>
        samples[Math.floor(x * (samples.length - 1))]).join('/'), 'same settle and ADC boundaries');
  }
}
compare(specs);
