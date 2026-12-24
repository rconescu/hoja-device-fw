/* Exercise the linked RP2040 HOME-edge handoff with modeled debounced input. */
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

function exercise({ active, held, pressed, allowed }) {
  const mcu = new RP2040();
  mcu.loadBootrom(bootromB1);
  mcu.flash.fill(0xff);
  for (let offset = 0; offset < firmware.length; offset += 512) {
    const target = firmware.readUInt32LE(offset + 12) - 0x10000000;
    const length = firmware.readUInt32LE(offset + 16);
    assert.ok(target >= 0 && target + length <= mcu.flash.length);
    mcu.flash.set(firmware.subarray(offset + 32, offset + 32 + length), target);
  }
  const core = mcu.core[0];
  const address = name => {
    assert.ok(symbols[name] !== undefined, `missing target symbol ${name}`);
    return symbols[name];
  };
  const write = (name, value) => mcu.writeUint8(address(name), Number(value));
  const read = name => Boolean(mcu.readUint8(address(name)));
  const stubs = new Map();
  let requests = 0, stopped = 0;
  stubs.set(address('hover_access_safe') & ~1, pointer => {
    // mapper_input_s: uint16_t inputs[64], then bool presses[64]; HOME=20.
    mcu.writeUint8(pointer + 128 + 20, Number(pressed));
  });
  stubs.set(address('transport_bt_request_native_standby') & ~1,
    () => { ++requests; return Number(allowed); });
  stubs.set(address('floss_timer_stop') & ~1, () => { ++stopped; });

  function invoke(name) {
    const exit = 0x20041f80;
    core.PC = address(name) & ~1;
    core.SP = 0x20041f00;
    core.LR = exit | 1;
    core.registers[0] = 0;
    for (let step = 0; step < 25000; ++step) {
      if (core.PC === exit) return core.registers[0];
      const mock = stubs.get(core.PC);
      if (mock) {
        core.registers[0] = mock(core.registers[0]) ?? 0;
        core.PC = core.LR & ~1;
      } else mcu.step();
    }
    assert.fail(`${name} did not return, PC ${core.PC.toString(16)}`);
  }

  write('_switch_resume_active', active);
  write('_switch_resume_home_down', held);
  invoke('_bt_hal_switch_resume_home_poll');
  const result = { requests, stopped, active: read('_switch_resume_active'),
    pending: read('_native_wake_requested'), held: read('_switch_resume_home_down') };
  if (result.pending) {
    assert.equal(invoke('transport_bt_take_native_wake_request'), 1);
    assert.equal(invoke('transport_bt_take_native_wake_request'), 0);
  }
  return result;
}

assert.deepEqual(exercise({active: false, held: false, pressed: true, allowed: true}),
  {requests: 0, stopped: 0, active: false, pending: false, held: false});
assert.deepEqual(exercise({active: true, held: false, pressed: false, allowed: true}),
  {requests: 0, stopped: 0, active: true, pending: false, held: false});
assert.deepEqual(exercise({active: true, held: true, pressed: true, allowed: true}),
  {requests: 0, stopped: 0, active: true, pending: false, held: true});
assert.deepEqual(exercise({active: true, held: false, pressed: true, allowed: false}),
  {requests: 1, stopped: 0, active: true, pending: false, held: true});
assert.deepEqual(exercise({active: true, held: false, pressed: true, allowed: true}),
  {requests: 1, stopped: 2, active: false, pending: true, held: true});
console.log('PASS linked RP2040 early HOME handoff cases');
