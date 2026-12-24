/* Run the linked Switch OUT-report parser and firmware power hook on RP2040 code. */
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

function exercise(reportId, subcommand) {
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
  const packet = 0x20040000;
  for (let i = 0; i < 64; i++) mcu.writeUint8(packet + i, 0);
  mcu.writeUint8(packet, reportId);
  mcu.writeUint8(packet + 10, subcommand);
  const events = [];
  let haptics = 0;
  const stubs = new Map([
    // The target uses short enums: byte 0 is TP_EVT_POWERCOMMAND (3),
    // byte 1 is TP_POWERCOMMAND_SHUTDOWN (0). Ignore unused upper bytes.
    [address('transport_evt_cb') & ~1, () => { events.push(core.registers[0] & 0xffff); }],
    [address('ns_haptics_rumble_translate') & ~1, () => { haptics++; }],
  ]);
  const exit = 0x20041f80;
  core.PC = address('ns_protocol_process_outputreport') & ~1;
  core.SP = 0x20041f00;
  core.LR = exit | 1;
  core.registers[0] = packet;
  core.registers[1] = 64;
  for (let step = 0; step < 30000; ++step) {
    if (core.PC === exit) return { events, haptics };
    const stub = stubs.get(core.PC);
    if (stub) {
      stub();
      core.PC = core.LR & ~1;
    } else mcu.step();
  }
  assert.fail(`Switch OUT parser did not return, PC ${core.PC.toString(16)}`);
}

assert.deepEqual(exercise(0x01, 0x06), { events: [3], haptics: 0 });
assert.deepEqual(exercise(0x01, 0x08), { events: [], haptics: 1 });
assert.deepEqual(exercise(0x10, 0x06), { events: [], haptics: 1 });
console.log('PASS linked Switch power-command and shipment-command separation');
