/* Execute the linked RP2040 radio task and RGB context reader without hardware. */
import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { readFileSync } from 'node:fs';
import { resolve } from 'node:path';
import { pathToFileURL } from 'node:url';

const [modulePath, romPath, uf2, elf] = process.argv.slice(2);
assert.ok(elf, 'pass rp2040js module, boot ROM, UF2 and matching ELF');
const { RP2040 } = await import(pathToFileURL(resolve(modulePath)));
const { bootromB1 } = await import(pathToFileURL(resolve(romPath)));
const symbols = Object.fromEntries(execFileSync('arm-none-eabi-nm', [elf], { encoding: 'utf8' })
  .split('\n').filter(line => /^[0-9a-f]+ /i.test(line)).map(line => {
    const [address, , name] = line.trim().split(/\s+/);
    return [name, parseInt(address, 16)];
  }));
for (const name of ['_bt_hal_task', '_pairing_mode', 'rgb_rules_live_context',
  'esp32_hci_take_radio_fault'])
  assert.ok(symbols[name] !== undefined, `missing target symbol ${name}`);

const mcu = new RP2040();
mcu.loadBootrom(bootromB1);
mcu.flash.fill(0xff);
const firmware = readFileSync(uf2);
for (let offset = 0; offset < firmware.length; offset += 512) {
  const target = firmware.readUInt32LE(offset + 12) - 0x10000000;
  const length = firmware.readUInt32LE(offset + 16);
  assert.ok(target >= 0 && target + length <= mcu.flash.length);
  mcu.flash.set(firmware.subarray(offset + 32, offset + 32 + length), target);
}
const core = Array.isArray(mcu.core) ? mcu.core[0] : mcu.core;
const stubs = new Map();
let faultPending = true;
let restarts = 0;
function stub(name, action) {
  assert.ok(symbols[name] !== undefined, `missing stub target ${name}`);
  stubs.set(symbols[name] & ~1, action);
}
function stubIfPresent(name, action = () => 0) {
  if (symbols[name] !== undefined) stub(name, action);
}
function invoke(name, arg = 0, second = 0) {
  const exitPc = 0x20041f80;
  core.PC = symbols[name] & ~1;
  core.SP = 0x20041f00;
  core.LR = exitPc | 1;
  core.registers[0] = arg;
  core.registers[1] = second;
  for (let step = 0; step < 20000; ++step) {
    if (core.PC === exitPc) return core.registers[0];
    const mock = stubs.get(core.PC);
    if (mock) {
      core.registers[0] = mock(core.registers[0], core.registers[1], core.registers[2]) ?? 0;
      core.PC = core.LR & ~1;
    } else mcu.step();
  }
  assert.fail(`${name} did not return, PC ${core.PC.toString(16)}`);
}

stubIfPresent('esp32_hci_backend_task');
stub('esp32_hci_take_radio_fault', () => {
  const fault = faultPending;
  faultPending = false;
  return Number(fault);
});
// The optimizer inlines the restart request. Intercept only the lower-level
// stack bring-up so the target task still exercises its restart state machine.
stub('_bt_hal_stack_start', () => { ++restarts; return 1; });
for (const name of ['floss_poll', '_bt_hal_switch_hid_liveness_poll',
  'gcu_grip_trace_visual_task', 'ble_config_task', '_bt_hal_ble_config_poll',
  '_bt_hal_config_app_poll', '_bt_hal_try_send', 'tasks_set_deadline'])
  stubIfPresent(name);
stubIfPresent('hoja_fifo_bt_inbound_pop', () => 0);

mcu.writeUint8(symbols._pairing_mode, 1);
invoke('_bt_hal_task', 1_000_000);
let context = invoke('rgb_rules_live_context');
assert.equal(context & (1 << 8), 1 << 8, 'radio fault reaches RGB context');
assert.equal(context & (1 << 5), 1 << 5, 'pairing state reaches RGB context');
assert.equal(restarts, 1, 'radio restart requested once');

mcu.writeUint8(symbols._pairing_mode, 0);
invoke('_bt_hal_task', 4_000_001);
context = invoke('rgb_rules_live_context');
assert.equal(context & ((1 << 8) | (1 << 5)), 0, 'expired fault and pairing clear');
assert.equal(restarts, 1, 'no duplicate radio restart');
console.log('PASS compiled RP2040 radio task to RGB fault and pairing context');
