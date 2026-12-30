#!/usr/bin/env python3
"""Compile selected production function bodies in host integration tests.

Extraction fails if a function is renamed or its opening/closing syntax changes.
The generated file is disposable and must never be edited as a test fixture.
"""

from pathlib import Path
import re
import sys


def extract(source: str, name: str) -> str:
    pattern = rf"(?m)^(?:static )?(?:void|bool|next_t|core_reportformat_t) {re.escape(name)}\([^;]*?\)\n\{{"
    matches = list(re.finditer(pattern, source, re.S))
    if len(matches) != 1:
        raise SystemExit(f"expected one definition of {name}, found {len(matches)}")
    start = matches[0].start()
    close = re.search(r"(?m)^}\n", source[matches[0].end():])
    if close is None:
        raise SystemExit(f"no end of {name}")
    end = matches[0].end() + close.end()
    body = source[start:end]
    if re.search(r"(?m)^static (?:void|bool|next_t|core_reportformat_t) ", body[len(matches[0].group()):]):
        raise SystemExit(f"nested definition while extracting {name}")
    return body


if len(sys.argv) < 2:
    raise SystemExit("usage: extract-floss-hal-callbacks.py path-to-HAL-source [callback ...]")
source = Path(sys.argv[1]).read_text()
required = {
    "_bt_hal_on_connected": (
        "floss_gap_bond_find(host)", "console_hosts_match_connected(", "settings_commit_blocks()"
    ),
    "_bt_hal_gap_event": ("FLOSS_GAP_EVT_PAIRING_COMPLETE", "ns_api_hook_set_usbpair("),
    "_bt_hal_try_send": ("profiles_host_handoff_state()", "core_get_generated_report(",
                         "floss_hid_send_input_now("),
    "_bt_hal_host_auto_begin": ("console_hosts_plan_attempts(", "_bt_hal_host_page("),
    "_bt_hal_host_auto_stop": ("_host_last_valid = false",),
    "_bt_hal_host_auto_advance": ("_bt_hal_host_page(", "_bt_hal_host_auto_stop()"),
    "_bt_hal_host_page_tick": ("floss_hid_disconnect()", "_bt_hal_host_auto_advance()"),
    "_bt_hal_call_done": ("autodetect_bt_call_result(connected)",),
    "_bt_hal_call_timeout": ("_bt_hal_host_page_tick(", "_bt_hal_call_done(false)"),
    "_bt_hal_reconnect_saved_host": ("console_hosts_plan_attempts(", "floss_hid_connect(",
                                     "floss_gap_bond_find("),
    "_bt_hal_is_stored_identity_valid": ("bytes[0]", "bytes[1]"),
    "transport_bt_host_paired": ("case CORE_REPORTFORMAT_SWPRO:",
                                 "_bt_hal_is_stored_identity_valid("),
    "transport_bt_forget_host": ("console_hosts_forget_legacy_preflight(mac)",
                                 "floss_gap_bond_forget(&addr)",
                                 "settings_commit_blocks()"),
    "_order_load": ("AUTO_HOST_SWITCH", "_order_next = 0"),
    "_order_has": ("_order_len",),
    "_host_format": ("AUTO_HOST_SWITCH", "AUTO_HOST_WII", "AUTO_HOST_STEAM"),
    "_order_step": ("transport_bt_host_paired(f)",),
    "_dongle_carries": ("AUTODETECT_DONGLE",),
    "_wireless_plan": ("_order_load()", "_order_step(&host, true)"),
    "_switch_to": ("_switch_pending = true",),
    "_order_walk": ("_order_step(&host, false)",),
    "autodetect_bt_calling": ("PHASE_BT_HOST",),
    "autodetect_bt_call_result": ("_order_walk()",),
    "autodetect_take_switch": ("_switch_pending = false",),
    "dongle_api_gamepad_hook_config_rx": ("webusb_session_capture()", "_bt_hal_dongle_webusb_sink"),
    "dongle_api_gamepad_hook_app_unread": ("webusb_session_capture()", "_bt_hal_dongle_webusb_sink"),
    "_bt_hal_dongle_task": ("webusb_command_handler_session(", "webusb_session_current("),
    "_bt_hal_dongle_sink_send_session": ("webusb_session_current(session)",
                                         "dongle_api_gamepad_config_send(data, size)"),
    "_bt_hal_dongle_sink_send_input_session": ("webusb_session_current(session)",
                                               "dongle_api_gamepad_bulk_send(data, size)"),
    "_bt_hal_dongle_tick": ("_bt_hal_dongle_send_app()", "floss_link_set_input(",
                            "gcu_output_rgb_accept(sys_hal_core_num())",
                            "_dongle_have_report = false"),
}
functions = sys.argv[2:] or ("_bt_hal_on_connected", "_bt_hal_gap_event")
for function in functions:
    if function not in required:
        raise SystemExit(f"unsupported callback: {function}")
    tokens = required[function]
    body = extract(source, function)
    if any(token not in body for token in tokens):
        raise SystemExit(f"{function} contract moved; update the test seam")
    print(body)
