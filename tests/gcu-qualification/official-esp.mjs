import assert from 'node:assert/strict';
import { spawn } from 'node:child_process';
import { once } from 'node:events';
import { copyFile, mkdtemp, readFile, rm } from 'node:fs/promises';
import { createConnection, createServer } from 'node:net';
import { tmpdir } from 'node:os';
import { join, resolve } from 'node:path';
import { pathToFileURL } from 'node:url';

const [checkout, playwright, chrome, emulator, config, startImage, bridge] = process.argv.slice(2);
const { chromium } = await import(pathToFileURL(resolve(playwright)));

async function reservePort() {
  const socket = createServer().listen(0, '127.0.0.1');
  await once(socket, 'listening');
  const { port } = socket.address();
  await new Promise(resolve => socket.close(resolve));
  return port;
}
const origin = 'http://localhost:' + await reservePort();
const uart = await reservePort();
const temporary = await mkdtemp(join(tmpdir(), 'gcu-official-esp-'));
const flash = join(temporary, 'flash.bin');
await copyFile(startImage, flash);
const child = spawn(resolve(emulator), ['--config', resolve(config), '--chip', 'esp32',
  '--firmware', flash, '--log-color', 'never', '--strap-mode', '0x02',
  '--save-state', '--uart-tcp', '127.0.0.1:' + uart], { stdio: ['ignore', 'inherit', 'inherit'] });
const emulatorDone = once(child, 'exit');
const server = spawn(process.execPath, ['tools/serve.mjs', '--port', new URL(origin).port], { cwd: checkout });
let browser, link;
try {
  await Promise.race([once(server.stdout, 'data'), once(server, 'exit').then(() => {
    throw new Error('Vendor server exited');
  })]);
  link = createConnection({ port: uart, host: '127.0.0.1' });
  await once(link, 'connect');
  link.setNoDelay(true);
  browser = await chromium.launch({ executablePath: chrome, headless: true });
  const page = await browser.newPage({ serviceWorkers: 'block' });
  await page.exposeFunction('uartWrite', async bytes => {
    await new Promise((resolve, reject) => link.write(Uint8Array.from(bytes),
      error => error ? reject(error) : resolve()));
  });
  await page.exposeFunction('uartRead', async size => {
    if (!link.readableLength && !link.destroyed) {
      await new Promise(resolve => {
        const ready = () => {
          clearTimeout(timeout);
          link.removeListener('readable', ready);
          resolve();
        };
        const timeout = setTimeout(ready, 80);
        link.once('readable', ready);
      });
    }
    return Array.from(link.read(Math.min(size, link.readableLength)) ?? []);
  });

  const components = new Map([
    ['bootloader.bin', 0x1000], ['partition-table.bin', 0x8000], ['hoja_hci_bridge.bin', 0x10000],
  ]);
  await page.route('**/*', async route => {
    const url = new URL(route.request().url());
    const name = url.pathname.split('/').at(-1);
    if (url.hostname === 'raw.githubusercontent.com' && url.pathname.includes('/HOJA-ESP32-HCI-Bridge/')) {
      if (components.has(name)) {
        return route.fulfill({ body: await readFile(join(bridge, name)),
          headers: { 'access-control-allow-origin': '*' } });
      }
    }
    return url.origin === origin ? route.continue() : route.abort();
  });
  await page.addInitScript(() => {
    const onlyDevice = {
      vendorId: 0x1a86, productId: 0x7522,
      async open() { this.opened = true; },
      async close() { this.opened = false; },
      async claimInterface() {},
      async clearHalt() {},
      configuration: { interfaces: [{ interfaceNumber: 0, alternate: { endpoints: [
        { type: 'bulk', direction: 'in', endpointNumber: 2 },
        { type: 'bulk', direction: 'out', endpointNumber: 2 },
      ] } }] },
      async controlTransferOut(setup) {
        if (![0xa1, 0x9a, 0xa4].includes(setup.request)) throw new Error('Unknown CH340 request');
        return { status: 'ok' };
      },
      async transferOut(endpoint, bytes) {
        if (endpoint !== 2) throw new Error('Wrong CH340 OUT endpoint');
        await globalThis.uartWrite(Array.from(bytes));
        return { status: 'ok', bytesWritten: bytes.length };
      },
      async transferIn(endpoint, size) {
        if (endpoint !== 2) throw new Error('Wrong CH340 IN endpoint');
        return { status: 'ok', data: new DataView(Uint8Array.from(await globalThis.uartRead(size)).buffer) };
      },
    };
    const browserUsb = new EventTarget();
    browserUsb.getDevices = async () => [onlyDevice];
    Object.defineProperty(navigator, 'usb', { value: browserUsb });
  });
  page.on('console', message => {
    if (message.text().includes('ESP TEST:')) console.log(message.text());
  });
  await page.goto(origin, { waitUntil: 'domcontentloaded' });
  const result = await page.evaluate(async () => {
    const { EspFlasher, downloadBasebandImages } = await import('/src/sections/wireless/esp-flasher.js');
    const { CHANNELS } = await import('/src/sections/wireless/channels.js');
    const flasher = new EspFlasher({ log: line => console.log('ESP TEST: ' + line) });
    try {
      const images = await downloadBasebandImages({ images: CHANNELS.bridge.images });
      const chip = await flasher.connect('usb');
      let percent = 0;
      await flasher.write(images, value => { percent = value; });
      return { chip, percent, eraseFirst: flasher.eraseFirst };
    } finally {
      await flasher.close();
    }
  });
  assert.match(result.chip, /ESP32/);
  assert.equal(result.percent, 100);
  assert.equal(result.eraseFirst, false);
  child.kill('SIGINT');
  await emulatorDone;
  const restored = await readFile(flash);
  for (const [name, offset] of components) {
    const expected = await readFile(join(bridge, name));
    assert.deepEqual(restored.subarray(offset, offset + expected.length), expected);
  }
  console.log('PASS official HHL wireless updater wrote all three exact bridge regions to ESP32 emulated flash');
} finally {
  link?.destroy();
  if (browser) await browser.close();
  server.kill();
  if (child.exitCode === null && child.signalCode === null) child.kill('SIGTERM');
  await emulatorDone;
  await rm(temporary, { recursive: true, force: true });
}
