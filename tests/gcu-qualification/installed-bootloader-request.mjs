/* Exercise the exact owner-captured RP2040 loader's update-request dispatch.
 * The private binary is supplied at runtime; no device data is committed.
 * Only the main dispatch is executed. USB and application-validity callees
 * are modeled, so this is not physical updater or watchdog qualification.
 */
import assert from 'node:assert/strict';
import { createHash } from 'node:crypto';
import { readFileSync } from 'node:fs';
import { resolve } from 'node:path';
import { pathToFileURL } from 'node:url';

const [modulePath, romPath, imagePath] = process.argv.slice(2);
if (!modulePath || !romPath || !imagePath)
  throw new Error('Usage: node installed-bootloader-request.mjs rp2350js/index.js bootroms/index.js private-bootloader.bin');
const { RP2040 } = await import(pathToFileURL(resolve(modulePath)));
const { bootromB1 } = await import(pathToFileURL(resolve(romPath)));
const image = readFileSync(imagePath);
assert.equal(image.length, 0x8000);
assert.equal(createHash('sha256').update(image).digest('hex'),
  'ce38fd7b51d65dbb7cdcc287925514b7924ef41d38e3ff4ab9c460903bf08c48');

const SCRATCH0 = 0x4005800c;
const SCRATCH1 = 0x40058010;
const UPDATE = 0x44505548;
const INVERSE = (~UPDATE) >>> 0;
// Addresses fingerprint this exact captured image. The two callees are
// intercepted before executing unrelated flash, USB or application code.
const MAIN = 0x1000037c;
const STAGE = 0x100011b8;
const APP_VALID = 0x100002d4;
const APP_START = 0x100003ae;
const USB_RUN = 0x10002740;

function dispatch(first, second, appValid) {
  const mcu = new RP2040();
  mcu.loadBootrom(bootromB1);
  mcu.flash.fill(0xff);
  mcu.flash.set(image, 0);
  const core = Array.isArray(mcu.core) ? mcu.core[0] : mcu.core;
  core.SP = 0x20041000;
  core.PC = MAIN;
  core.LR = 0x1000fffd;
  mcu.writeUint32(SCRATCH0, first);
  mcu.writeUint32(SCRATCH1, second);
  const events = [];
  for (let step = 0; step < 100; ++step) {
    if (core.PC === STAGE || core.PC === APP_VALID) {
      events.push(core.PC === STAGE ? 'stage' : 'app-valid');
      if (core.PC === APP_VALID) core.registers[0] = Number(appValid);
      core.PC = core.LR & ~1;
    } else if (core.PC === APP_START || core.PC === USB_RUN) {
      events.push(core.PC === APP_START ? 'app' : 'usb');
      return { events, scratch: [mcu.readUint32(SCRATCH0), mcu.readUint32(SCRATCH1)] };
    } else {
      mcu.step();
    }
  }
  assert.fail(`Installed loader dispatch did not reach a terminal path: ${core.PC.toString(16)}`);
}

assert.deepEqual(dispatch(UPDATE, INVERSE, true),
  { events: ['app-valid', 'usb'], scratch: [0, 0] });
assert.deepEqual(dispatch(UPDATE, INVERSE, false),
  { events: ['app-valid', 'usb'], scratch: [0, 0] });
assert.deepEqual(dispatch(UPDATE, 0, true).events,
  ['stage', 'app-valid', 'app']);
assert.deepEqual(dispatch(0, 0, true).events,
  ['stage', 'app-valid', 'app']);
assert.deepEqual(dispatch(0, 0, false).events,
  ['stage', 'app-valid', 'app-valid', 'usb']);
assert.deepEqual(dispatch(0x4e434248, (~0x4e434248) >>> 0, true).events,
  ['stage', 'app-valid', 'app']);
console.log('PASS exact installed RP2040 loader update-request dispatch (6 cases)');
