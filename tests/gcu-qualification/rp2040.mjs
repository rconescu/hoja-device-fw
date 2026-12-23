import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { pathToFileURL } from 'node:url';

const [emulator, rom, ramHelper, ...flashImages] = process.argv.slice(2);
const { RP2040 } = await import(pathToFileURL(emulator));
const { bootromB1 } = await import(pathToFileURL(rom));

function loadUf2(path, base, memory) {
  const image = readFileSync(path);
  assert.ok(image.length && image.length % 512 === 0);
  for (let offset = 0; offset < image.length; offset += 512) {
    assert.equal(image.readUInt32LE(offset), 0x0a324655);
    const address = image.readUInt32LE(offset + 12) - base;
    const length = image.readUInt32LE(offset + 16);
    assert.ok(address >= 0 && address + length <= memory.length);
    memory.set(image.subarray(offset + 32, offset + 32 + length), address);
  }
}

const mcu = new RP2040();
mcu.loadBootrom(bootromB1);
mcu.flash.fill(0x5a);
loadUf2(ramHelper, 0x20000000, mcu.sram);
// Enter at the RAM UF2 entry point. BOOTSEL carrying it there is a separate boundary.
mcu.core.PC = 0x20000000;
mcu.core.SP = 0x20042000;
const pins = [24, 25, 26];
const timeline = [];
let previous = '';
function step(mcu) {
  if (!mcu.core.waiting) {
    mcu.clock.tick(8 * mcu.core.executeInstruction());
  } else {
    const delay = mcu.clock.nanosToNextAlarm;
    if (!Number.isFinite(delay)) return false;
    mcu.clock.tick(delay);
  }
  return true;
}
for (let i = 0; i < 1_000_000 && mcu.clock.nanos < 180_000_000; i++) {
  if (!step(mcu)) break;
  const state = pins.map(pin => {
    const gpio = mcu.gpio[pin];
    return gpio.outputEnable ? Number(gpio.value) : '-';
  }).join('');
  if (state !== previous) timeline.push([mcu.clock.nanos, state]);
  previous = state;
}
const states = timeline.map(([, state]) => state);
assert.deepEqual(states, ['---', '--0', '1-0', '110', '010', '01-']);
for (const [before, after, minimumMs] of [[2, 3, 19], [3, 4, 19], [4, 5, 99]]) {
  assert.ok(timeline[after][0] - timeline[before][0] >= minimumMs * 1_000_000);
}
assert.ok(mcu.flash.every(byte => byte === 0x5a), 'RAM helper changed modeled flash');
console.log('PASS compiled RAM helper GPIO24/25/26, timing and unchanged flash', timeline);

for (const argument of flashImages) {
  const [vectorAddress, image] = argument.split("=", 2);
  const target = new RP2040();
  target.loadBootrom(bootromB1);
  loadUf2(image, 0x10000000, target.flash);
  // Model the ROM handoff from XIP. The emulator does not provide core 1.
  const vectors = new DataView(target.flash.buffer, target.flash.byteOffset + Number(vectorAddress), 8);
  target.core.SP = vectors.getUint32(0, true);
  target.core.PC = (vectors.getUint32(4, true) & ~1) >>> 0;
  let status = 'instruction budget reached';
  for (let i = 0; i < 250_000; i++) {
    if (!step(target)) {
      status = 'waited without a scheduled interrupt';
      break;
    }
  }
  console.log('OBSERVED flash image', image, 'vector offset=' + vectorAddress, status,
    'PC=0x' + target.core.PC.toString(16), 'USB main control=0x' +
    target.readUint32(0x50110040).toString(16),
    'ADC control=0x' + target.readUint32(0x4004c000).toString(16),
    'DMA0 remaining=' + target.readUint32(0x50000008),
    'DMA0 control=0x' + target.readUint32(0x5000000c).toString(16));
}
