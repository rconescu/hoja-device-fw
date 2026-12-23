import { spawn } from 'node:child_process';
import { createServer } from 'node:net';
import { once } from 'node:events';
import { pathToFileURL } from 'node:url';

const [checkout, playwright, chrome, buildVersion = "1798029733"] = process.argv.slice(2);
const { chromium } = await import(pathToFileURL(playwright));
const reservation = createServer().listen(0, '127.0.0.1');
await once(reservation, 'listening');
const { port } = reservation.address();
await new Promise(resolve => reservation.close(resolve));
const origin = `http://localhost:${port}`;
const server = spawn(process.execPath, ['tools/serve.mjs', '--port', String(port)], { cwd: checkout });
let browser;
try {
  await Promise.race([once(server.stdout, 'data'), once(server, 'exit').then(() => {
    throw new Error('Vendor application server exited');
  })]);
  browser = await chromium.launch({ executablePath: chrome, headless: true });
  const page = await browser.newPage({ serviceWorkers: 'block' });
  const manifest = 'https://raw.githubusercontent.com/HandHeldLegend/hoja-device-fw/main/builds/gcu_1/manifest.json';
  await page.route('**/*', route => {
    const url = new URL(route.request().url());
    if (url.href === manifest) {
      return route.fulfill({
        json: { fw_version: Number(buildVersion) + 1 },
        headers: { 'access-control-allow-origin': '*' },
      });
    }
    if (url.href === 'https://raw.githubusercontent.com/HandHeldLegend/HOJA-ESP32-HCI-Bridge/main/manifest.json') {
      return route.fulfill({ json: { fw_version: 0xb005 }, headers: { 'access-control-allow-origin': '*' } });
    }
    return url.origin === origin || url.protocol === 'data:' ? route.continue() : route.abort();
  });
  await page.goto(origin, { waitUntil: 'domcontentloaded' });
  console.log('Loaded unchanged HHL application:', await page.title());
  const results = await page.evaluate(async ({ buildVersion, manifest }) => {
    const { device, isListedUsb } = await import('/src/device/hoja-device.js');
    const { LAYOUT, createStruct, encodeText, decodeText } = await import('/src/device/struct.js');
    const { createBackup, parseBackup, planRestore, applyRestore } = await import('/src/sections/backup/backup.js');
    const { familyOf, reportedVersion, supportsBridge, resolveModuleUpdate } = await import('/src/sections/wireless/channels.js');
    const { session: vendorSession } = await import('/src/device/session.js');
    const { checkForFirmwareUpdate } = await import('/src/firmware/updater.js');
    const checks = [];
    function check(ok, label) {
      if (!ok) throw new Error(label);
      checks.push(label);
    }

    const tables = Object.fromEntries(Object.entries(LAYOUT.blocks).map(([kind, blocks]) =>
      [kind, blocks.map(entry => createStruct(entry.struct))]));
    const block = (kind, name) => tables[kind][LAYOUT.blocks[kind].find(entry => entry.key === name).index];
    const gamepad = block('config', 'gamepad');
    gamepad.gamepad_mac_address = [2, 0, 0, 0, 0, 1];
    const info = block('static', 'device');
    info.name = encodeText('GCU 1', info.name.length);
    info.fw_version = buildVersion;
    info.manifest_url = encodeText(manifest, info.manifest_url.length);
    info.firmware_url = encodeText(manifest.replace('manifest.json', 'gcu_1.uf2'), info.firmware_url.length);
    const bt = block('static', 'bluetooth');
    bt.part_number = encodeText("ESP32 HCI", bt.part_number.length);
    bt.external_update_supported = 1;
    bt.external_version_number = 0xb005;
    bt.bluetooth_bdr_supported = 1;
    bt.bluetooth_ble_supported = 1;

    function snapshot() { return tables.config.map(entry => entry.buffer.slice()); }
    let persisted = snapshot();
    let active = 0;
    const profiles = Array.from({ length: 4 }, snapshot);
    const names = ['', '', '', ''];
    let incoming = [], waiting;
    const transcripts = [];
    let dropCommand = false;
    function receive(bytes) {
      const reply = { status: 'ok', data: new DataView(Uint8Array.from(bytes).buffer) };
      if (waiting) {
        const { resolve } = waiting;
        waiting = null;
        resolve(reply);
      } else {
        incoming.push(reply);
      }
    }
    const configInterface = {
      interfaceNumber: 1,
      alternates: [{ interfaceClass: 0xff, interfaceSubclass: 0, endpoints: [
        { type: 'bulk', direction: 'in', endpointNumber: 2 },
        { type: 'bulk', direction: 'out', endpointNumber: 2 },
      ] }],
    };
    const usb = {
      vendorId: 0x057e, productId: 0x2009, productName: 'GC Ultimate 1',
      configuration: { interfaces: [configInterface] },
      async open() { this.opened = true; },
      async close() {
        this.opened = false;
        waiting?.reject(new Error('emulated disconnect'));
        waiting = null;
        incoming = [];
      },
      async selectConfiguration(number) { if (number !== 1) throw new Error('Wrong configuration'); },
      async claimInterface(number) { if (number !== 1) throw new Error('Wrong interface'); },
      async releaseInterface() {},
      transferIn(endpoint, size) {
        if (endpoint !== 2 || size !== 64) throw new Error('Wrong IN transfer');
        return incoming.length ? Promise.resolve(incoming.shift())
          : new Promise((resolve, reject) => { waiting = { resolve, reject }; });
      },
      async transferOut(endpoint, data) {
        if (endpoint !== 2) throw new Error('Wrong OUT transfer');
        const bytes = Array.from(new Uint8Array(data.buffer ?? data, data.byteOffset ?? 0, data.byteLength));
        const [id, a, b, c] = bytes;
        transcripts.push(bytes);
        if (id === 1 || id === 3) {
          const contents = tables[id === 1 ? 'config' : 'static'][a].buffer;
          for (let offset = 0; offset < contents.length; offset += 32) {
            const chunk = contents.subarray(offset, offset + 32);
            receive([id, a, chunk.length, offset / 32, ...chunk]);
          }
          receive([id, a, 0, 255]);
        } else if (id === 2 && c !== 255) {
          tables.config[a].buffer.set(bytes.slice(4, 4 + b), c * 32);
        } else if (id === 4 && !dropCommand) {
          if (a === 0 && b === LAYOUT.commands.gamepad.SAVE_ALL) persisted = snapshot();
          receive([4, a, b, 1]);
        } else if (id === 7) {
          if (a === 1) {
            profiles[active] = snapshot();
            active = b;
            tables.config.forEach((entry, index) => entry.buffer.set(profiles[b][index]));
          }
          if (a === 2) names[b] = new TextDecoder().decode(Uint8Array.from(bytes.slice(4)));
          if (a === 3) profiles[b] = (c === active ? snapshot() : profiles[c]).map(x => x.slice());
          const name = new Uint8Array(24);
          name.set(new TextEncoder().encode(names[b]));
          receive([7, a, 1, 4, active, b, ...name]);
        } else if (id === 5) {
          receive([0xfe, ...Array(31).fill(0)]);
        }
        return { status: 'ok', bytesWritten: bytes.length };
      },
    };
    check(isListedUsb(usb), 'Official USB filter recognizes a Switch-mode controller');
    check(await device.open(usb) === true && device.transport === 'usb', 'Official WebUSB connects');
    check(!device.missing.config.length && !device.missing.static.length, 'All 17 config/static blocks decoded');
    check(decodeText(device.static.device.name) === 'GCU 1' &&
      device.static.device.fw_version === buildVersion, 'Board and firmware version decoded');
    check(reportedVersion(device.static.bluetooth) === 0xb005 &&
      familyOf(0xb005) === 'bridge' && supportsBridge(device.static.bluetooth), 'Stock HCI bridge identified');
    check(familyOf(0xa02c) === 'legacy', 'Original ESP32 release classified as legacy');
    const future = await checkForFirmwareUpdate();
    check(vendorSession.info.firmwareUrl.endsWith('/gcu_1/gcu_1.uf2') &&
      future.state === 'available' && future.latest === buildVersion + 1,
      'Vendor updater offers a newer upstream UF2 when its manifest advances');
    const current = await resolveModuleUpdate(device.static.bluetooth);
    check(current.latest === 0xb005 && !current.available, 'Wireless updater recognizes current stock bridge');
    const migration = await resolveModuleUpdate({ part_number: bt.part_number, external_version_number: 0xa02c });
    check(migration.available && migration.migrate, 'Wireless updater offers legacy-to-bridge migration');
    const legacy = await resolveModuleUpdate({ part_number: encodeText('ESP32', 24), external_version_number: 0xa02c });
    check(legacy.needsControllerUpdate && !legacy.available, 'Wireless updater gates migration on controller support');

    for (const [group, field, value, label] of [
      ['analog', 'l_deadzone', 137, 'Stick dead zone'],
      ['analog', 'l_exp_scaler', 42, 'Analog scaling'],
      ['analog', 'lx_center', 21, 'Stick center calibration bytes'],
      ['hover', 'hover_calibration_set', 1, 'Trigger calibration block'],
      ['imu', 'imu_gyro_sensitivity', [33, 100, 100], 'IMU settings'],
      ['rgb', 'rgb_brightness', 50, 'RGB'],
      ['haptic', 'haptic_strength', 42, 'Haptics'],
      ['gamepad', 'gamepad_default_mode', 2, 'Default operating mode'],
    ]) {
      device.config[group][field] = value;
      await device.sendBlock(group, device.config[group].buffer.slice());
      await device.requestBlock(group);
      check(String(device.config[group][field]) === String(value) &&
        String(block('config', group)[field]) === String(value), label);
    }

    const mapping = device.config.input.input_profile_switch;
    mapping[0].static_output = 3;
    device.config.input.input_profile_switch = mapping;
    await device.sendBlock('input', device.config.input.buffer.slice());
    await device.requestBlock('input');
    check(device.config.input.input_profile_switch[0].static_output === 3, 'Button remapping');
    const gates = device.config.analog.joy_config_l;
    gates[0].in_angle = 13;
    device.config.analog.joy_config_l = gates;
    await device.sendBlock('analog', device.config.analog.buffer.slice());
    await device.requestBlock('analog');
    check(device.config.analog.joy_config_l[0].in_angle === 13, 'Gateplate settings');

    for (const [group, command] of [['analog', 'CALIBRATE_START'], ['analog', 'CALIBRATE_STOP'],
      ['imu', 'CALIBRATE_START'], ['haptic', 'TEST_STRENGTH'], ['input', 'DEFAULT_ALL']]) {
      check((await device.sendConfigCommand(group, command)).status, `Command ${group}.${command} acknowledged`);
    }
    check((await device.readProfiles()).names.length === 4, 'Four profile slots decoded');
    check(await device.renameProfile(2, 'Arcade') === 'Arcade', 'Profile name round trip');
    check(await device.copyProfile(0, 2) && await device.switchProfile(2) &&
      (await device.readProfiles()).active === 2, 'Profile copy and switch');
    const session = {
      config: device.config, info: { name: 'GCU 1', fwVersion: buildVersion },
      commit: (key, options) => device.sendBlock(key, options.bytes), save: () => device.save(),
    };
    const backup = parseBackup(JSON.stringify(await createBackup(session)));
    device.config.analog.l_deadzone = 199;
    await device.sendBlock('analog', device.config.analog.buffer.slice());
    const plan = await planRestore(backup, session, { calibration: true });
    check(await applyRestore(plan, session), 'Official backup restore and save');
    check(block('config', 'analog').l_deadzone === 137, 'Restored bytes match the backup');
    await device.disconnect();
    tables.config.forEach((entry, index) => entry.buffer.set(persisted[index]));
    await device.open(usb);
    check(device.config.analog.l_deadzone === 137, 'Restored setting survives a simulated power cycle');

    const [boot, rom, radio] = ['RESET_TO_BOOTLOADER', 'RESET_TO_ROM_BOOTLOADER', 'ENABLE_BLUETOOTH_UPLOAD']
      .map(name => LAYOUT.commands.gamepad[name]);
    await device.rebootToBootloader();
    await device.rebootToRomBootloader();
    await device.sendConfigCommand('gamepad', 'ENABLE_BLUETOOTH_UPLOAD');
    check([boot, rom, radio].every(command => transcripts.some(p => p[0] === 4 && p[1] === 0 && p[2] === command)),
      'Correct RP2040 boot, ROM boot and radio-update commands');
    check(await device.open({ vendorId: 0x2e8a, productId: 0x0003 }) === 'bootloader', 'RP2040 ROM update identity');
    check(await device.open({ vendorId: 0x1a86, productId: 0x7522 }) === 'esp32-update', 'CH340 update identity');
    dropCommand = true;
    check(!(await device.sendConfigCommand('gamepad', 'SAVE_ALL', 100)).status, 'Lost save acknowledgement is reported');
    await device.disconnect();
    return checks;
  }, { buildVersion: Number(buildVersion), manifest });
  console.log(results.map(check => 'PASS ' + check).join('\n'));
} finally {
  if (browser) await browser.close();
  server.kill();
}
