import { spawn } from 'node:child_process';
import { once } from 'node:events';
import { mkdtemp, rm } from 'node:fs/promises';
import { createServer } from 'node:net';
import { tmpdir } from 'node:os';
import { join, resolve } from 'node:path';
import { createInterface } from 'node:readline';
import { pathToFileURL } from 'node:url';

const [checkout, playwright, chrome, board, extensionCheck] = process.argv.slice(2);
if (extensionCheck && !['--extension-retention', '--extension-retention-gid2',
                        '--extension-retention-startup'].includes(extensionCheck)) {
  throw new Error('Unknown virtual-controller option: ' + extensionCheck);
}
const { chromium } = await import(pathToFileURL(resolve(playwright)));
const temporary = await mkdtemp(join(tmpdir(), 'gcu-config-'));
const flash = join(temporary, 'flash.bin');
const reservation = createServer().listen(0, '127.0.0.1');
await once(reservation, 'listening');
const { port } = reservation.address();
await new Promise(resolve => reservation.close(resolve));
const origin = 'http://localhost:' + port;
const server = spawn(process.execPath, ['tools/serve.mjs', '--port', String(port)], { cwd: checkout });
let child, closed, browser, rpc = Promise.resolve();

function restart() {
  child = spawn(resolve(board), [flash], { stdio: ['pipe', 'pipe', 'inherit'] });
  closed = once(child, 'close');
  const reader = createInterface({ input: child.stdout });
  const iterator = reader[Symbol.asyncIterator]();
  return async command => {
    child.stdin.write(command + '\n');
    const replies = [];
    for (;;) {
      const line = await iterator.next();
      if (line.done) throw new Error('Virtual controller exited while executing ' + command.slice(0, 30));
      if (line.value === '.') return replies;
      if (!/^([0-9a-f]{2})+$/.test(line.value)) throw new Error('Invalid virtual USB reply: ' + line.value);
      replies.push(Array.from(Buffer.from(line.value, 'hex')));
    }
  };
}

let transport = restart();
async function readExtension(command, tick) {
  const immediate = await transport(command);
  return [...immediate, ...(tick ? await transport('T') : [])];
}
async function readStartupConfiguration() {
  const replies = await transport('R ba0200');
  const reply = replies[0] ?? [];
  if (replies.length !== 1 || reply.length !== 7 ||
      Buffer.from(reply.slice(0, 4)).toString('hex') !== 'ba020000') {
    throw new Error('BA/2 startup configuration read failed');
  }
  return reply.slice(4, 6); // HHL may change the active profile in byte 6.
}
try {
  await Promise.race([once(server.stdout, 'data'), once(server, 'exit').then(() => {
    throw new Error('Vendor server exited');
  })]);
  let extensionSnapshot;
  if (extensionCheck) {
    await transport('G');
    const rgbSet = await readExtension('R b4010623', true);
    const turboSet = await readExtension('R b301010101326400', true);
    const faceRecord = Buffer.alloc(36);
    faceRecord[0] = 0; // Mapped Switch A output triggers V4 playback.
    faceRecord[1] = 1;
    faceRecord[2] = 4;
    faceRecord[4] = 1; // Emit A for 100 ms.
    faceRecord[6] = 100;
    const faceSet = await readExtension('R b5040101' + faceRecord.toString('hex'), true);
    if (extensionCheck === '--extension-retention-startup') {
      const startupSet = await readExtension('R ba020100005000', true);
      if (Buffer.from(startupSet[0] ?? []).toString('hex') !== 'ba020100500000') {
        throw new Error('Could not initialize optional BA/2 startup selector');
      }
    }
    if (Buffer.from(rgbSet[0] ?? []).toString('hex') !== 'b401060023' ||
        Buffer.from(turboSet[0] ?? []).toString('hex') !== 'b301010001' ||
        Buffer.from(faceSet[0] ?? []).toString('hex') !== 'b504010001') {
      throw new Error('Could not initialize optional RGB, turbo and face records');
    }
    extensionSnapshot = {
      hosts: await transport('O'),
      rgb: await readExtension('R b40105', true),
      turbo: await readExtension('R b30100', false),
      face: await readExtension('R b5040001', false),
      idle: await transport('i'),
      ...(extensionCheck === '--extension-retention-startup'
        ? { startup: await readStartupConfiguration() } : {}),
    };
    const hostHeader = await readExtension('R b101ff', false);
    const idleBytes = Buffer.from(extensionSnapshot.idle[0] ?? []).toString('hex');
    if (extensionSnapshot.hosts.length !== 1 || extensionSnapshot.hosts[0].length !== 120 ||
        Buffer.from(hostHeader[0] ?? []).toString('hex').slice(0, 10) !== 'b1010002ff' ||
        Buffer.from(extensionSnapshot.rgb[0] ?? []).toString('hex') !== 'b401050023' ||
        Buffer.from(extensionSnapshot.turbo[0] ?? []).toString('hex').slice(16, 22) !== '013264' ||
        Buffer.from(extensionSnapshot.face[0] ?? []).toString('hex') !==
          'b504000001' + faceRecord.toString('hex') ||
        (extensionCheck === '--extension-retention-startup' &&
          Buffer.from(extensionSnapshot.startup).toString('hex') !== '5000') ||
        (extensionCheck === '--extension-retention-gid2' &&
          idleBytes !== '474944322c01d3fe0af500')) {
      throw new Error('Optional records were not readable before the HHL session');
    }
  }
  browser = await chromium.launch({ executablePath: chrome, headless: true });
  const page = await browser.newPage({ serviceWorkers: 'block' });
  await page.route('**/*', route => new URL(route.request().url()).origin === origin
    ? route.continue() : route.abort());
  await page.exposeFunction('boardCommand', command => {
    rpc = rpc.then(async () => {
      if (command === 'reset') {
        child.stdin.end();
        const [code] = await closed;
        if (code) throw new Error('Virtual controller failed before the simulated restart');
        transport = restart();
        return [];
      }
      return transport(command);
    });
    return rpc;
  });
  await page.addInitScript(() => {
    const usb = new EventTarget();
    usb.getDevices = async () => [];
    Object.defineProperty(navigator, 'usb', { value: usb, configurable: true });
  });
  await page.goto(origin, { waitUntil: 'domcontentloaded' });
  const results = await page.evaluate(async () => {
    const { device } = await import('/src/device/hoja-device.js');
    const { createBackup, parseBackup, planRestore, applyRestore } = await import('/src/sections/backup/backup.js');
    const { LAYOUT } = await import('/src/device/struct.js');
    const checks = [];
    let replies = [];
    const run = async command => replies.push(...await globalThis.boardCommand(command));
    const check = (condition, label) => {
      if (!condition) throw new Error(label);
      checks.push(label);
    };
    const usb = {
      vendorId: 0x2e8a, productId: 0x10dd, productName: 'GCU 1',
      configuration: { interfaces: [{ interfaceNumber: 1, alternates: [{
        interfaceClass: 255, interfaceSubclass: 0, endpoints: [
          { endpointNumber: 2, direction: 'in', type: 'bulk' },
          { endpointNumber: 2, direction: 'out', type: 'bulk' },
        ],
      }] }] },
      async open() { this.opened = true; },
      async close() { this.opened = false; },
      async selectConfiguration() {},
      async claimInterface() {},
      async releaseInterface() {},
      async transferOut(endpoint, bytes) {
        if (endpoint !== 2) throw new Error('Wrong OUT endpoint');
        await run('R ' + Array.from(bytes, byte => byte.toString(16).padStart(2, '0')).join(''));
        return { status: 'ok', bytesWritten: bytes.byteLength };
      },
      async transferIn(endpoint) {
        if (endpoint !== 2) throw new Error('Wrong IN endpoint');
        while (this.opened && !replies.length) {
          await new Promise(resolve => setTimeout(resolve, 4));
          if (this.opened) await run('T');
        }
        if (!this.opened) throw new Error('Emulated disconnect');
        return { status: 'ok', data: new DataView(Uint8Array.from(replies.shift()).buffer) };
      },
    };
    async function powerCycle() {
      await device.disconnect();
      await run('reset');
      replies = [];
      await device.open(usb);
    }
    async function setDeadzone(value) {
      device.config.analog.l_deadzone = value;
      await device.sendBlock('analog', device.config.analog.buffer.slice());
    }
    await device.open(usb);
    check(!device.missing.config.length && !device.missing.static.length &&
      device.static.bluetooth.external_version_number === 0xb005, 'Actual app synchronized all 17 blocks with production handlers');
    const legacy = device.config.gamepad.gamepad_default_mode;
    check(legacy !== 255 && device.config.gamepad.gamepad_default_wireless === legacy &&
      [...device.config.imu.imu_gyro_sensitivity].join() === '105,131,96',
      'Production default-mode split and gyro version migration');

    await setDeadzone(137);
    check(await device.save(), 'Actual app received the firmware save acknowledgement');
    await powerCycle();
    check(device.config.analog.l_deadzone === 137, 'Saved setting survived restart in a fresh process');

    check(await device.renameProfile(1, 'Arcade') === 'Arcade' &&
      await device.copyProfile(0, 1) && await device.switchProfile(1), 'Production profile rename, copy and switch');
    await powerCycle();
    const profiles = await device.readProfiles();
    check(profiles.active === 1 && profiles.names[1] === 'Arcade', 'Selected profile and name persisted');

    const field = LAYOUT.enums.mapper_input_code_t;
    const code = name => field.find(entry => entry.name === name)?.value;
    const trigger = code('INPUT_CODE_LT_ANALOG');
    const lxLeft = code('INPUT_CODE_LX_LEFT');
    const lyUp = code('INPUT_CODE_LY_UP');
    const rxRight = code('INPUT_CODE_RX_RIGHT');
    check([trigger, lxLeft, lyUp, rxRight].every(Number.isInteger),
      'Official firmware layout identifies mapped analog inputs');
    check((await device.sendConfigCommand('input', 'DEFAULT_SWITCH')).status,
      'Official app reset Switch mapping through the production mapper');
    await device.requestBlock('input');
    check(device.config.input.input_profile_switch[lxLeft].output_mode === 2 &&
      device.config.input.input_profile_switch[lyUp].output_mode === 1 &&
      device.config.input.input_profile_switch[rxRight].output_mode === 0,
      'Official app read back Switch stick, D-pad and digital default modes');
    check((await device.sendConfigCommand('input', 'DEFAULT_GAMECUBE')).status,
      'Official app reset GameCube mapping through the production mapper');
    await device.requestBlock('input');
    check(device.config.input.input_profile_gamecube[trigger].output_mode === 2,
      'Official app read back GameCube analog-trigger default mode');
    // The app's hover command packs an operation in the high two bits, with 0x3f meaning all.
    check((await device.sendConfigCommand('hover', 0x7f)).status, 'Production trigger calibration starts');
    await run('H 100 200');
    await run('H 3800 3900');
    check((await device.sendConfigCommand('hover', 0)).status, 'Production trigger calibration stops');
    await device.requestBlock('hover');
    const ranges = device.config.hover.config;
    check(ranges.some(range => range.min === 100 && range.max === 3800) &&
      ranges.some(range => range.min === 200 && range.max === 3900) &&
      !(await device.sendConfigCommand('hover', 0x7e)).status, 'Trigger calibration ranges and invalid channel rejection');
    check(ranges[trigger].min === 100, 'Left trigger calibration stored in its proper slot');

    check((await device.sendConfigCommand('analog', 'CALIBRATE_START')).status, 'Production stick calibration starts');
    await run('S 2058 2031 2070 2020');
    check((await device.sendConfigCommand('analog', 'CALIBRATE_STOP')).status, 'Production stick calibration stops');
    await device.requestBlock('analog');
    check(device.config.analog.lx_center === 2058 && device.config.analog.ry_center === 2020,
      'Stick centers from modeled samples');

    const imuCalibrate = async () => {
      const result = device.sendConfigCommand('imu', 'CALIBRATE_START');
      await new Promise(resolve => setTimeout(resolve, 30));
      await run('I');
      return (await result).status;
    };
    check(await imuCalibrate(), 'Production dual-IMU calibration completes with modeled samples');
    await device.requestBlock('imu');
    check([...device.config.imu.imu_a_gyro_offsets].join() === '12,-7,4' &&
      [...device.config.imu.imu_b_gyro_offsets].join() === '13,-7,4', 'Both IMU biases match modeled samples');
    await run('E 1');
    check(!(await imuCalibrate()), 'IMU read failures return a failed calibration');
    await run('E 0');
    await device.requestBlock('imu');
    check([...device.config.imu.imu_a_gyro_offsets].join() === '12,-7,4', 'Failed calibration preserves previous offsets');

    const session = { config: device.config, info: { name: 'GCU 1', fwVersion: device.static.device.fw_version },
      commit: (block, options) => device.sendBlock(block, options.bytes), save: () => device.save() };
    const backup = parseBackup(JSON.stringify(await createBackup(session)));
    await setDeadzone(211);
    const restore = await planRestore(backup, session, { calibration: true });
    check(await applyRestore(restore, session), 'Official backup restore persists through production settings handlers');
    await powerCycle();
    check(device.config.analog.l_deadzone === 137 && device.config.analog.lx_center === 2058,
      'Restored settings and calibration survive restart');

    await setDeadzone(211);
    await run('F 64');
    check(!(await device.save()), 'Exhausted flash retries return failure to the official app');
    await powerCycle();
    check(device.config.analog.l_deadzone === 137, 'Torn records leave the prior settings readable');

    for (let sample = 0; sample < 64; sample++) {
      await setDeadzone(120 + sample);
      if (!await device.save()) throw new Error('Sustained save failed at iteration ' + sample);
    }
    await powerCycle();
    check(device.config.analog.l_deadzone === 183, '64 successful saves across record-pool wrap and restart');
    await device.disconnect();
    return checks;
  });
  for (const check of results) console.log('PASS ' + check);
  if (extensionSnapshot) {
    const after = {
      hosts: await transport('O'),
      rgb: await readExtension('R b40105', true),
      turbo: await readExtension('R b30100', false),
      face: await readExtension('R b5040001', false),
      idle: await transport('i'),
      ...(extensionCheck === '--extension-retention-startup'
        ? { startup: await readStartupConfiguration() } : {}),
    };
    if (JSON.stringify(after) !== JSON.stringify(extensionSnapshot)) {
      throw new Error('HHL settings saves changed an optional host, RGB, turbo, face, idle or startup record');
    }
    console.log('PASS HHL settings, calibration and 64 saves preserve optional host, RGB, turbo, face, idle and requested startup records');
  }
} finally {
  if (browser) await browser.close();
  child.stdin.end();
  const [exitCode] = await closed;
  server.kill();
  await rm(temporary, { recursive: true, force: true });
  if (exitCode) process.exitCode = 1;
}
