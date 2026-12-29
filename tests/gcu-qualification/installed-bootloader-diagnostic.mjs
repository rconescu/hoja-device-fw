/* Execute the owner-captured loader's app admission and vector handoff with
 * the exact uninstalled diagnostic BIN. Paths are supplied at runtime; no
 * private bootloader bytes are published. Peripherals and application boot
 * after the vector are outside this emulator check.
 */
import assert from 'node:assert/strict';
import { createHash } from 'node:crypto';
import { readFileSync } from 'node:fs';
import { resolve } from 'node:path';
import { pathToFileURL } from 'node:url';

const [modulePath, romPath, bootPath, appPath] = process.argv.slice(2);
if (!modulePath || !romPath || !bootPath || !appPath)
  throw new Error('Provide rp2350js, RP2040 ROM, private installed bootloader and diagnostic BIN paths');
const { RP2040 } = await import(pathToFileURL(resolve(modulePath)));
const { bootromB1 } = await import(pathToFileURL(resolve(romPath)));
const boot = readFileSync(bootPath);
const app = readFileSync(appPath);
const sha = bytes => createHash('sha256').update(bytes).digest('hex');
assert.equal(boot.length, 0x8000);
assert.equal(sha(boot), 'ce38fd7b51d65dbb7cdcc287925514b7924ef41d38e3ff4ab9c460903bf08c48');
assert.equal(sha(app), '0cab7283f76a956814d770b595e28108c7faffe7e76fd5b2e4f379ef9a2ff65f');

function loaded() {
  const mcu = new RP2040();
  mcu.loadBootrom(bootromB1);
  mcu.flash.fill(0xff);
  mcu.flash.set(boot, 0);
  mcu.flash.set(app.subarray(0x8000), 0x8000);
  const core = mcu.core[0];
  core.SP = 0x20041000;
  core.LR = 0x20041f81;
  return { mcu, core };
}

const admission = loaded();
admission.core.PC = 0x100002d4; // Fingerprinted app-valid entry in installed loader.
for (let step = 0; step < 20000 && admission.core.PC !== 0x20041f80; ++step)
  admission.mcu.step();
assert.equal(admission.core.PC, 0x20041f80);
assert.equal(admission.core.registers[0], 1);

const handoff = loaded();
const resetVector = app.readUInt32LE(0x8104) & ~1;
assert.ok(resetVector >= 0x10008000 && resetVector < 0x100ef000);
handoff.core.PC = 0x100003ae; // Fingerprinted app-start entry in installed loader.
for (let step = 0; step < 20000 && handoff.core.PC !== resetVector; ++step)
  handoff.mcu.step();
assert.equal(handoff.core.PC, resetVector);
console.log('PASS installed loader admitted diagnostic app and reached its reset vector');
