/* Run the compiled R4K disconnect and timer callbacks with modeled power and FLOSS. */
import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { readFileSync } from 'node:fs';
import { resolve } from 'node:path';
import { pathToFileURL } from 'node:url';

const [modulePath, romPath, uf2, elf, gripOption] = process.argv.slice(2);
const gripShutdown = gripOption === '--grip-shutdown';
const { RP2040 } = await import(pathToFileURL(resolve(modulePath)));
const { bootromB1 } = await import(pathToFileURL(resolve(romPath)));
const firmware = readFileSync(uf2);
const symbols = Object.fromEntries(execFileSync('arm-none-eabi-nm', [elf], { encoding: 'utf8' })
  .split('\n').filter(line => /^[0-9a-f]+ /i.test(line)).map(line => {
    const [address, , name] = line.trim().split(/\s+/);
    return [name, parseInt(address, 16)];
  }));
const nativeStandby = symbols._native_standby_pending !== undefined;
const hostAuto = symbols._host_last_valid !== undefined;
const rgbContext = symbols.rgb_rules_set_console_type !== undefined &&
  symbols.rgb_rules_live_context !== undefined;
if (process.argv.includes('--rgb-context'))
  assert.ok(rgbContext, 'RGB console-context functions missing from target binary');

const cases = [
  { name: 'saved Switch host is paged', page: true },
  ...(gripShutdown ? [
    { name: 'host-terminated Switch HID closes without a page', reason: 0x13, noGrace: true },
    { name: 'host power-off closes without a page', reason: 0x15, noGrace: true },
    { name: 'late GAP termination cancels an armed grace page', gapLate: true, noGrace: true },
    { name: 'peer HID channel close then local ACL close shuts down',
      channelClose: true, reason: 0x16, noGrace: true },
    { name: 'peer HID channel close with missed HID callback shuts down at GAP',
      channelClose: true, gapChannel: true, reason: 0x16, noGrace: true },
    { name: 'local HID channel close retains reconnect grace',
      channelClose: true, localClose: true, reason: 0x16, page: true },
    { name: 'stale-handle channel close retains reconnect grace',
      channelClose: true, staleHandle: true, reason: 0x16, page: true },
    { name: 'peer channel close followed by ACL timeout retains reconnect grace',
      channelClose: true, reason: 0x08, page: true },
    { name: 'ACL loss masquerading as peer close cannot arm Grip shutdown',
      channelClose: true, closeStatus: 0x08, reason: 0x16, page: true },
    { name: 'host virtual-cable unplug shuts down before local link close',
      virtualUnplug: true, reason: 0x16, noGrace: true },
    { name: 'other-mode virtual-cable unplug retains its existing shutdown',
      virtualUnplug: true, mode: 1, reason: 0x16, noGrace: true },
    { name: 'stale virtual-cable unplug cannot stop a later session',
      virtualUnplugOnly: true },
  ] : [{ name: 'flag-off host termination retains existing grace policy', reason: 0x13, page: true }]),
  ...(!gripShutdown && symbols.gcu_grip_trace_note !== undefined ? [
    { name: 'trace explicit remote L2CAP close without changing reconnect policy',
      channelClose: true, closeStatus: 0xff02, reason: 0x16, page: true, traceClose: 4 },
    { name: 'trace ACL timeout close without changing reconnect policy',
      channelClose: true, closeStatus: 0x08, reason: 0x08, page: true, traceClose: 8 },
  ] : []),
  ...(!gripShutdown && symbols._bt_hal_on_control !== undefined
    ? [{ name: hostAuto ? 'flag-off virtual-cable unplug loses the exact bond'
                        : 'flag-off virtual-cable unplug retains the legacy page attempt',
         virtualUnplug: true, reason: 0x16,
         ...(hostAuto ? { noGrace: true } : { page: true }) }]
    : []),
  ...(symbols._bt_hal_switch_acl_down !== undefined
    ? [{ name: 'GAP-only link loss starts the saved-host path', gapOnly: true, page: true }]
    : []),
  ...(symbols._bt_hal_switch_hid_liveness_poll !== undefined
    ? [{ name: 'stale HID session starts the saved-host path', hidStale: true, page: true }]
    : []),
  ...(symbols._bt_hal_switch_suspend_tick !== undefined ? [
    { name: 'HID suspend is canceled by immediate resume', suspend: 'cancel' },
    { name: nativeStandby ? 'HID suspend requests guarded standby' : 'HID suspend requests shutdown', suspend: 'standby' },
    { name: nativeStandby ? 'HID resume cancels pending suspend standby' : 'HID resume after shutdown request remains pending', suspend: 'late-cancel' },
  ] : []),
  { name: 'busy HID waits then pages', busy: true, page: true },
  { name: 'window expires during a page', elapsed: 30_000_000, cancel: true },
  { name: 'battery falls below reserve during a page', lowAfter: true, cancel: true },
  { name: 'battery telemetry expires during a page', staleAfter: true, cancel: true },
  { name: 'configuration takes over', configAfter: true },
  { name: 'manual shutdown remains pending', manualShutdown: true, noGrace: true },
  { name: 'other operating mode shuts down as before', mode: 1, noGrace: true },
  { name: 'missing bond shuts down as before', missingBond: true, noGrace: true },
  { name: 'erased host shuts down as before', erasedHost: true, noGrace: true },
  { name: 'unavailable charger status shuts down as before', missingPmic: true, noGrace: true },
];

for (const scenario of cases) {
  const mcu = new RP2040();
  mcu.loadBootrom(bootromB1);
  mcu.flash.fill(0xff);
  for (let offset = 0; offset < firmware.length; offset += 512) {
    const target = firmware.readUInt32LE(offset + 12) - 0x10000000;
    const length = firmware.readUInt32LE(offset + 16);
    assert.ok(target >= 0 && target + length <= mcu.flash.length);
    mcu.flash.set(firmware.subarray(offset + 32, offset + 32 + length), target);
  }
  const core = Array.isArray(mcu.core) ? mcu.core[0] : mcu.core;
  let config = false, fresh = true, mv = 4050, hidState = 0, nativeAllowed = false;
  let pages = 0, cancellations = 0, haptics = 0;
  const trace = [];
  const armed = new Map();
  const stubs = new Map();

  function address(name) {
    assert.ok(symbols[name] !== undefined, `missing target symbol ${name}`);
    return symbols[name];
  }

  function stub(name, action) {
    stubs.set(address(name) & ~1, action);
  }

  function writeFlag(name, value) {
    // Several actual BSS byte symbols have odd addresses on the target.
    mcu.writeUint8(address(name), Number(value));
  }

  function flag(name) {
    return Boolean(mcu.readUint8(address(name)));
  }
  const nativePending = () => nativeStandby && flag('_native_standby_pending');

  stub('core_current_reportformat', () => scenario.mode ?? 0);  // Switch Pro = 0.
  stub('ble_config_active', () => Number(config));
  stub('autodetect_pending', () => 0);
  stub('esp32_hci_battery_mv', () => mv);
  stub('battery_get_status', pointer => { mcu.writeUint32(pointer, Number(!scenario.missingPmic)); });
  stub('fuelgauge_driver_get_status', pointer => {
    mcu.writeUint32(pointer, 0);
    mcu.writeUint16(pointer + 4, Number(fresh));  // Display freshness followed by display SOC.
  });
  stub('floss_hid_state', () => hidState);
  stub('floss_hid_disconnect', () => { ++cancellations; });
  stub('floss_timer_stop', timer => { armed.delete(timer); });
  stub('floss_timer_start', (timer, delay) => { armed.set(timer, delay); });
  stub('floss_gap_set_scan', () => 0);
  stub('transport_evt_cb', () => 0);
  // The ring and USB packetization have separate sanitizer tests. Here the
  // linked target must pass the actual event, reason and handle to that ring.
  if (symbols.gcu_grip_trace_note !== undefined)
    stub('gcu_grip_trace_note', (event, detail, aux) => {
      trace.push([event, detail, aux & 0xffff]);
    });
  // Native-wake builds make a second standby eligibility check at grace exit.
  // This suite isolates the earlier grace callbacks; standby has its own tests.
  if (symbols.transport_bt_request_native_standby !== undefined)
    stub('transport_bt_request_native_standby', () => {
      if (nativeAllowed) writeFlag('_native_standby_pending', true);
      return Number(nativeAllowed);
    });
  stub('pcm_direct_set', pointer => { assert.equal(mcu.readUint32(pointer), 0); ++haptics; });
  stub('_bt_hal_reconnect_saved_host', () => { ++pages; });
  // This callback test does not execute boot initialization, which normally
  // fills the wrapped libc function table. Model only the relevant memset.
  if (symbols.__wrap_memset !== undefined)
    stub('__wrap_memset', destination => {
      for (let offset = 0; offset < core.registers[2]; ++offset)
        mcu.writeUint8(destination + offset, core.registers[1]);
      return destination;
    });
  if (symbols.profiles_cancel_host_profile !== undefined)
    stub('profiles_cancel_host_profile', () => 0);
  if (hostAuto) {
    // The full multi-host build requires its last connected host and an exact
    // bond. Other fixtures exercise that matcher; isolate reconnect policy here.
    writeFlag('_host_last_valid', true);
    // FLOSS deletes the Classic bond before delivering VIRTUAL_CABLE_UNPLUG
    // to the application. The legacy HHL slot still has its old key, but the
    // optional exact-bond route can no longer pass its reconnect guard.
    stub('_bt_hal_host_last_paired', () => Number(!scenario.missingBond &&
      !scenario.erasedHost && !scenario.virtualUnplug));
    stub('_bt_hal_host_page', () => { ++pages; return 1; });
  }

  function invoke(name, arg = 0, second = 0, third = 0, fourth = 0) {
    const exitPc = 0x20041f80;
    core.PC = address(name) & ~1;
    core.SP = 0x20041f00;
    core.LR = exitPc | 1;
    core.registers[0] = arg;
    core.registers[1] = second;
    core.registers[2] = third;
    core.registers[3] = fourth;
    for (let step = 0; step < 20000; ++step) {
      if (core.PC === exitPc) return;
      const mock = stubs.get(core.PC);
      if (mock) {
        core.registers[0] = mock(core.registers[0], core.registers[1], core.registers[2]) ?? 0;
        core.PC = core.LR & ~1;
      } else mcu.step();
    }
    assert.fail(`${name} did not return, PC ${core.PC.toString(16)}`);
  }

  // Supply synthetic in-memory settings for the production saved-host check.
  // These offsets are the R4K's gamepadConfig_s.host_mac_switch and
  // switchpairConfig_s.link_key from settings_shared_types.h.
  const gamepadBlock = 0x20040000;
  const switchPairBlock = 0x20040100;
  mcu.writeUint32(address('gamepad_config'), gamepadBlock);
  mcu.writeUint32(address('switchpair_config'), switchPairBlock);
  mcu.writeUint8(gamepadBlock + 24, scenario.erasedHost ? 0xff : 0x02);
  mcu.writeUint8(gamepadBlock + 25, scenario.erasedHost ? 0xff : 0x01);
  if (!scenario.missingBond) mcu.writeUint8(switchPairBlock + 1, 0xa5);
  writeFlag('_connected', true);
  writeFlag('_shutdown_pending', Boolean(scenario.manualShutdown));
  if (rgbContext && !scenario.virtualUnplugOnly) {
    // Run the linked RGB rules engine, then verify that the production radio
    // callback clears its console context on session teardown.
    invoke('rgb_rules_set_console_type', 2); // CONSOLE_TYPE_SWITCH_2
    invoke('rgb_rules_live_context');
    assert.equal(core.registers[0] & (1 << 10), 1 << 10, scenario.name);
  }
  if (scenario.virtualUnplugOnly) {
    writeFlag('_connected', false);
    invoke('_bt_hal_on_control', 5);
    assert.equal(flag('_shutdown_pending'), false, scenario.name);
    console.log('PASS compiled R4K reconnect grace', scenario.name);
    continue;
  }
  if (gripShutdown)
    mcu.writeUint16(address('_grip_peer_channel_handle'), 0xffff); // boot init
  if (scenario.channelClose) {
    mcu.writeUint16(address('_wii_acl_handle'), 0x40);
    invoke('_bt_hal_on_channel_close', 0, Number(Boolean(scenario.localClose)),
      scenario.staleHandle ? 0x41 : 0x40, scenario.closeStatus ?? 0xff02);
    if (gripShutdown) {
      const expected = scenario.localClose || scenario.staleHandle ||
        (scenario.closeStatus !== undefined && scenario.closeStatus !== 0xff02) ? 0xffff : 0x40;
      assert.equal(mcu.readUint16(address('_grip_peer_channel_handle')), expected, scenario.name);
    }
    if (scenario.traceClose)
      assert.ok(trace.some(([event, detail, aux]) =>
        event === 9 && detail === scenario.traceClose && aux === 0x40), scenario.name);
  }
  if (scenario.suspend) {
    const timer = address('_switch_suspend_timer');
    invoke('_bt_hal_on_control', 3);
    if (symbols.gcu_grip_trace_note !== undefined)
      assert.ok(trace.some(([event, detail]) => event === 2 && detail === 3), scenario.name);
    assert.equal(flag('_switch_suspend_pending'), true, scenario.name);
    assert.equal(armed.get(timer), 500000, scenario.name);
    if (scenario.suspend === 'cancel') {
      invoke('_bt_hal_on_control', 4);
      assert.equal(flag('_switch_suspend_pending'), false, scenario.name);
      assert.equal(nativePending(), false, scenario.name);
      assert.equal(flag('_shutdown_pending'), false, scenario.name);
      assert.equal(armed.has(timer), false, scenario.name);
    } else {
      nativeAllowed = true;
      invoke('_bt_hal_switch_suspend_tick', timer);
      assert.equal(flag('_switch_suspend_pending'), false, scenario.name);
      assert.equal(nativePending(), nativeStandby, scenario.name);
      assert.equal(flag('_shutdown_pending'), !nativeStandby, scenario.name);
      if (scenario.suspend === 'late-cancel') {
        invoke('_bt_hal_on_control', 4);
        assert.equal(nativePending(), false, scenario.name);
        assert.equal(flag('_shutdown_pending'), !nativeStandby, scenario.name);
      }
    }
    console.log('PASS compiled R4K reconnect grace', scenario.name);
    continue;
  }
  if (scenario.virtualUnplug) {
    invoke('_bt_hal_on_control', 5);
    assert.equal(flag('_shutdown_pending'), gripShutdown && scenario.mode !== 1, scenario.name);
  }
  if (scenario.gapChannel) {
    const event = 0x20041000;
    mcu.writeUint32(event, 4); // FLOSS_GAP_EVT_DISCONNECTED
    mcu.writeUint16(event + 2, 0x40);
    mcu.writeUint8(event + 10, scenario.reason);
    invoke('_bt_hal_gap_event', event);
  } else {
    invoke(scenario.gapOnly ? '_bt_hal_switch_acl_down'
      : scenario.hidStale ? '_bt_hal_switch_hid_liveness_poll' : '_bt_hal_on_disconnected',
      scenario.gapOnly ? 1 : scenario.reason ?? 0x08);
  }
  if (scenario.gapLate) {
    assert.equal(flag('_switch_resume_active'), true, scenario.name);
    const event = 0x20041000;
    // The target uses a short enum: type at 0, handle at 2, address at 4,
    // status at 10. Host clang's default enum layout is different.
    mcu.writeUint32(event, 4); // FLOSS_GAP_EVT_DISCONNECTED
    mcu.writeUint16(event + 2, 0x40);
    mcu.writeUint8(event + 10, 0x13); // remote user terminated
    mcu.writeUint16(address('_wii_acl_handle'), 0x40);
    assert.equal(mcu.readUint16(address('_wii_acl_handle')), 0x40);
    assert.equal(mcu.readUint8(event + 10), 0x13);
    invoke('_bt_hal_gap_event', event);
  }
  if (symbols.gcu_grip_trace_note !== undefined) {
    if (!scenario.gapOnly && !scenario.hidStale)
      assert.ok(trace.some(([event, detail]) =>
        event === 3 && detail === (scenario.reason ?? 0x08)), scenario.name);
    if (scenario.gapLate)
      assert.ok(trace.some(([event, detail, aux]) =>
        event === 4 && detail === 0x13 && aux === 0x40), scenario.name);
  }
  assert.equal(flag('_connected'), false, scenario.name);
  if (rgbContext) {
    invoke('rgb_rules_live_context');
    assert.equal(core.registers[0] & (1 << 10), 0, `${scenario.name}: RGB console context`);
  }
  if (scenario.noGrace) {
    assert.equal(flag('_switch_resume_active'), false, scenario.name);
    assert.equal(flag('_shutdown_pending'), true, scenario.name);
    assert.equal(armed.size, 0, scenario.name);
  } else {
    const resume = address('_switch_resume_timer');
    const reconnect = address('_reconnect_timer');
    assert.equal(flag('_switch_resume_active'), true, scenario.name);
    assert.equal(flag('_shutdown_pending'), false, scenario.name);
    assert.equal(armed.get(resume), 250000, scenario.name);
    assert.equal(armed.get(reconnect), 250000, scenario.name);
    assert.equal(haptics, 1, scenario.name);
    invoke(scenario.gapOnly ? '_bt_hal_switch_acl_down'
      : scenario.hidStale ? '_bt_hal_switch_hid_liveness_poll' : '_bt_hal_on_disconnected',
      scenario.gapOnly ? 1 : 0x08);
    assert.equal(haptics, 1, scenario.name);
    if (scenario.page) {
      if (scenario.busy) {
        hidState = 1;
        armed.delete(reconnect);
        invoke('_bt_hal_reconnect_handler', reconnect);
        assert.equal(pages, 0, scenario.name);
        assert.equal(armed.get(reconnect), 250000, scenario.name);
        hidState = 0;
      }
      invoke('_bt_hal_reconnect_handler', reconnect);
      assert.equal(pages, 1, scenario.name);
    } else {
      hidState = 1;
      config = Boolean(scenario.configAfter);
      fresh = !scenario.staleAfter;
      mv = scenario.lowAfter ? 3450 : 4050;
      mcu.clock.tick((scenario.elapsed ?? 250000) * 1000);
      invoke('_bt_hal_switch_resume_tick', resume);
      assert.equal(flag('_switch_resume_active'), false, scenario.name);
      assert.equal(flag('_shutdown_pending'), Boolean(scenario.cancel), scenario.name);
      assert.equal(cancellations, Number(Boolean(scenario.cancel)), scenario.name);
      assert.equal(armed.size, 0, scenario.name);
    }
  }
  console.log('PASS compiled R4K reconnect grace', scenario.name);
}
