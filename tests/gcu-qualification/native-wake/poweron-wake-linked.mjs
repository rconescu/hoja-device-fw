/* Execute the exact packaged RP2040 power-on hook with modeled early-boot inputs. */
import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { readFileSync } from 'node:fs';
import { resolve } from 'node:path';
import { pathToFileURL } from 'node:url';

const [modulePath, romPath, uf2, elf, hostOption] = process.argv.slice(2);
assert.ok(hostOption === undefined || hostOption === '--host-manual', 'unknown host policy option');
const hostManual = hostOption === '--host-manual';
const { RP2040 } = await import(pathToFileURL(resolve(modulePath)));
const { bootromB1 } = await import(pathToFileURL(resolve(romPath)));
const firmware = readFileSync(uf2);
const symbols = Object.fromEntries(execFileSync('arm-none-eabi-nm', [elf], { encoding: 'utf8' })
  .split('\n').filter(line => /^[0-9a-f]+ /i.test(line)).map(line => {
    const [address, , name] = line.trim().split(/\s+/);
    return [name, parseInt(address, 16)];
  }));
const earlyRgb = symbols.gcu_poweron_wake_rgb_tick !== undefined;
const wakeTrace = symbols.gcu_grip_trace_note !== undefined;

function exercise({ mode = 0, transport = 4, modeChosen = true,
                    bonded = true, nativeBond = true,
                    classicHostMatches = true,
                    battery = true, batteryInit = true, batteryRetry = true,
                    plugged = false, pmic = 0, millivolts = 4200,
                    hostAllowed = true, expectedStage } = {}) {
  const mcu = new RP2040();
  mcu.loadBootrom(bootromB1);
  mcu.flash.fill(0xff);
  assert.equal(firmware.length % 512, 0);
  for (let offset = 0; offset < firmware.length; offset += 512) {
    const target = firmware.readUInt32LE(offset + 12) - 0x10000000;
    const length = firmware.readUInt32LE(offset + 16);
    assert.ok(target >= 0 && target + length <= mcu.flash.length);
    mcu.flash.set(firmware.subarray(offset + 32, offset + 32 + length), target);
  }
  const core = mcu.core[0];
  const address = name => {
    assert.ok(symbols[name] !== undefined, `missing target symbol ${name}`);
    return symbols[name] & ~1;
  };
  const boot = 0x20040000;
  // boot_info_s in this target: reportformat, transport, flags[2], pairing,
  // mode_chosen. battery_status_s: connected at 0, plugged at 3.
  mcu.writeUint8(boot, mode);
  mcu.writeUint8(boot + 1, transport);
  mcu.writeUint8(boot + 5, Number(modeChosen));
  // The current source guards native wake against a changed Classic host.
  const config = boot + 0x100;
  mcu.writeUint32(address('gamepad_config'), config);
  for (let i = 0; i < 6; ++i) mcu.writeUint8(config + 24 + i, classicHostMatches ? 3 : 4);
  if (hostManual)
    mcu.writeUint32(address('switchpair_config'), boot + 0x200);
  let samples = 0, wakes = 0, finalBusHz = 0, rgbInits = 0, rgbTicks = 0;
  const traceStages = [];
  const stubs = new Map([
    [address('boot_get_info'), () => boot],
    [address('battery_get_status'), pointer => {
      mcu.writeUint8(pointer, Number(battery));
      mcu.writeUint8(pointer + 3, Number(plugged));
    }],
    [address('battery_init_complete'), () => Number(batteryInit)],
    [address('battery_peek_status'), pointer => {
      mcu.writeUint8(pointer, Number(batteryRetry));
      mcu.writeUint8(pointer + 3, Number(plugged));
      return Number(batteryRetry);
    }],
    [address('transport_bt_host_paired'), () => Number(bonded)],
    [address('transport_mode_mac'), pointer => { mcu.writeUint8(pointer + 5, 7); }],
    [address('ns2_pairing_store_load'), (own, host, key) => {
      assert.equal(mcu.readUint8(own + 5), 7);
      for (let i = 0; i < 6; ++i) mcu.writeUint8(host + i, 3);
      mcu.writeUint8(key, 4);
      return Number(nativeBond);
    }],
    [address('power_source'), () => pmic],
    [address('sleep_ms'), () => {}],
    [address('watchdog_update'), () => {}],
    [address('radio_probe'), () => { samples++; return millivolts; }],
    [address('radio_probe_ns2_wake'), (bus, device, valid, own) => {
      assert.equal(device, 0x76);
      assert.equal(mcu.readUint8(own + 5), 7);
      const host = mcu.readUint32(core.SP);
      assert.equal(mcu.readUint8(host), 3);
      const result = mcu.readUint32(core.SP + 4);
      for (const offset of [0, 4, 8, 12]) mcu.writeUint32(result + offset, 0);
      mcu.writeUint8(result + 16, 1); // Confirmed own radio identity.
      wakes++;
      return 1;
    }],
    [address('i2c_init'), (bus, rate) => { finalBusHz = rate; return rate; }],
    [address('mapper_init'), () => {}],
    [address('rgb_init'), () => { rgbInits++; }],
    [address('rgb_task'), () => { rgbTicks++; }],
  ]);
  if (wakeTrace)
    stubs.set(address('gcu_grip_trace_note'), (event, stage) => {
      assert.equal(event, 10);
      traceStages.push(stage);
    });
  if (hostManual) {
    stubs.set(address('console_hosts_load'), () => 0); // No optional host record.
    stubs.set(address('console_hosts_legacy_wake_allowed'), (saved, legacyMac, legacyKey,
                                                              activeMac) => {
      assert.equal(saved, 0);
      assert.equal(mcu.readUint8(legacyMac), classicHostMatches ? 3 : 4);
      assert.equal(activeMac, 0);
      assert.ok(legacyKey);
      return Number(hostAllowed);
    });
  }
  const exit = 0x20041f80;
  core.PC = address('cb_hoja_poweron_wake');
  core.SP = 0x20041f00;
  core.LR = exit | 1;
  for (let step = 0; step < 100000; ++step) {
    if (core.PC === exit) {
      if (wakeTrace) {
        assert.equal(traceStages.length, 1);
        if (expectedStage !== undefined) assert.equal(traceStages[0], expectedStage);
      }
      return { samples, wakes, finalBusHz, rgbInits, rgbTicks };
    }
    const stub = stubs.get(core.PC);
    if (stub) {
      core.registers[0] = stub(...core.registers.slice(0, 4)) ?? 0;
      core.PC = core.LR & ~1;
    } else mcu.step();
  }
  assert.fail(`power-on hook did not return, PC ${core.PC.toString(16)}`);
}

const noRgb = { rgbInits: 0, rgbTicks: 0 };
const yesRgb = { rgbInits: Number(earlyRgb), rgbTicks: Number(earlyRgb) };
assert.deepEqual(exercise({ expectedStage: 15 }), { samples: 1, wakes: 1, finalBusHz: 400000, ...yesRgb });
assert.deepEqual(exercise({ modeChosen: false }),
                 { samples: 1, wakes: 1, finalBusHz: 400000, ...yesRgb });
assert.deepEqual(exercise({ bonded: false, expectedStage: 3 }), { samples: 0, wakes: 0, finalBusHz: 0, ...noRgb });
assert.deepEqual(exercise({ nativeBond: false, expectedStage: 4 }), { samples: 0, wakes: 0, finalBusHz: 0, ...noRgb });
assert.deepEqual(exercise({ classicHostMatches: false }), { samples: 0, wakes: 0, finalBusHz: 0, ...noRgb });
if (hostManual)
  assert.deepEqual(exercise({ hostAllowed: false }), { samples: 0, wakes: 0, finalBusHz: 0, ...noRgb });
assert.deepEqual(exercise({ mode: 2 }), { samples: 0, wakes: 0, finalBusHz: 0, ...noRgb });
assert.deepEqual(exercise({ transport: 2 }), { samples: 0, wakes: 0, finalBusHz: 0, ...noRgb });
assert.deepEqual(exercise({ battery: false }), { samples: 1, wakes: 1, finalBusHz: 400000, ...yesRgb });
assert.deepEqual(exercise({ battery: false, batteryInit: false, expectedStage: 2 }), { samples: 0, wakes: 0, finalBusHz: 0, ...noRgb });
assert.deepEqual(exercise({ battery: false, batteryRetry: false }), { samples: 0, wakes: 0, finalBusHz: 0, ...noRgb });
assert.deepEqual(exercise({ battery: false, plugged: true }), { samples: 0, wakes: 0, finalBusHz: 0, ...noRgb });
assert.deepEqual(exercise({ plugged: true }), { samples: 0, wakes: 0, finalBusHz: 0, ...noRgb });
assert.deepEqual(exercise({ pmic: -1 }), { samples: 0, wakes: 0, finalBusHz: 0, ...noRgb });
assert.deepEqual(exercise({ millivolts: 2950, expectedStage: 8 }), { samples: 1, wakes: 0, finalBusHz: 400000, ...noRgb });
console.log('PASS linked power-on wake startup and safety gates');
