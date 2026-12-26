import assert from 'node:assert/strict';
import { createHash } from 'node:crypto';
import { readFile } from 'node:fs/promises';
import { resolve } from 'node:path';
import { pathToFileURL } from 'node:url';

const checkout = process.argv[2];
if (!checkout) throw new Error('Pass the pinned HHL Gamepad Config checkout path');
const sourcePath = resolve(checkout, 'src/device/ble-link.js');
const sourceHash = createHash('sha256').update(await readFile(sourcePath)).digest('hex');
assert.equal(sourceHash, '3577b2e8a9728d5d06690103e073294d4660bffcce54ff212c58183e5564b1ee',
             'Official BLE client source differs from the reviewed revision');
const { BleLink } = await import(pathToFileURL(sourcePath));

const saved = new Map();
globalThis.localStorage = {
  getItem: key => saved.get(key) ?? null,
  setItem: (key, value) => saved.set(key, value),
};

class VirtualCharacteristic extends EventTarget {
  value = null;
  constructor(kind) { super(); this.kind = kind; }
  async startNotifications() { return this; }
  async stopNotifications() { return this; }
  async writeValueWithResponse(frame) {
    if (this.kind !== 'write') throw new Error('Wrong characteristic');
    if (frame[0] === 0x02)
      queueMicrotask(() => notify.notify([0x82, ...Array.from('ABXUDR', c => c.charCodeAt(0))]));
  }
  notify(bytes) {
    const value = Uint8Array.from(bytes);
    this.value = new DataView(value.buffer);
    this.dispatchEvent(new Event('characteristicvaluechanged'));
  }
}

const write = new VirtualCharacteristic('write');
const notify = new VirtualCharacteristic('notify');
const service = {
  async getCharacteristic(uuid) {
    return uuid.endsWith('11') ? write : notify;
  },
};
const device = new EventTarget();
device.id = 'virtual-gcu';
device.name = 'GCU 1';
device.gatt = {
  connected: false,
  async connect() { this.connected = true; return this; },
  async getPrimaryService() { return service; },
  disconnect() { this.connected = false; },
};

const link = new BleLink(device);
const events = { codes: 0, stopped: 0, paired: 0 };
link.addEventListener('code', () => { events.codes++; });
link.addEventListener('code-state', event => {
  if (event.detail.entered === 6 && event.detail.state === 'timeout') events.stopped++;
});
link.addEventListener('paired', () => { events.paired++; });

await link.open();
await link.requestCode();
assert.equal(events.codes, 1);

// Exact production failure frame: the token-store write was refused, so no
// PAIRED frame was emitted and HHL receives its existing terminal state.
notify.notify([0x83, 6, 2]);
assert.equal(events.stopped, 1);
assert.equal(events.paired, 0);
assert.equal(saved.size, 0);

await link.requestCode();
assert.equal(events.codes, 2);
notify.notify([0x84, ...Array.from({ length: 16 }, (_, i) => i + 1)]);
assert.equal(events.paired, 1);
assert.match(saved.get('hhl-config:ble-tokens'), /"virtual-gcu":"0102030405060708090a0b0c0d0e0f10"/);
link.close();
console.log('Official HHL BLE client handled terminal store failure and successful retry.');
