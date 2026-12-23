import { resolve } from 'node:path';
import { pathToFileURL } from 'node:url';

const [emulator, ...images] = process.argv.slice(2);
const { RP2040 } = await import(pathToFileURL(resolve(emulator)));

for (const image of images) {
  const entries = image === 'erased' ? ['ROM reset'] : ['ROM reset', 'flash stage 2'];
  for (const entry of entries) {
    const core = new RP2040();
    if (image !== 'erased') core.loadFirmware(resolve(image));
    if (entry === 'flash stage 2') {
      core.core[0].PC = 0x10000000;
      core.core[0].SP = 0x20042000;
    }
    let status = 'step budget reached';
    let usbEnabled = false;
    try {
      for (let i = 0; i < 1_500_000; i++) {
        core.step();
        if (i % 1024 === 0 && core.readUint32(0x50110040) & 1) {
          usbEnabled = true;
          status = 'USB enabled; enumeration remains untested';
          break;
        }
      }
    } catch (error) {
      status = error.message;
    }
    const pcs = core.core.map(cpu => '0x' + cpu.PC.toString(16));
    console.log(JSON.stringify({ image, entry, status, usbEnabled, pcs }));
  }
}
