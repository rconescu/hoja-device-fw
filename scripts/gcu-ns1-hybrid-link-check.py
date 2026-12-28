#!/usr/bin/env python3
"""Build isolated ESP32 bridge variants for link and diagnostic checks.

This never opens USB or runs a flash command. It does not implement Switch 1
wake or produce an installable release image.
"""

import argparse
import hashlib
import io
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import tarfile


ROOT = Path(__file__).resolve().parent.parent
GIT_DIR = Path(subprocess.check_output(
    ["git", "rev-parse", "--absolute-git-dir"], cwd=ROOT, text=True).strip())
BRIDGE = GIT_DIR / "research/HOJA-ESP32-HCI-Bridge"
IDF = GIT_DIR / "research/esp-idf-v5.5.7"
TOOLS = GIT_DIR / "research/idf-tools"
BRIDGE_REV = "e2e9f03fe4edaf882eceaa3e4e05a7398c9f348e"
IDF_REV = "90072eb93770b5edeea9fe97456a240fc71645fd"
CONTROLLER_SYMBOLS = (
    "config_ld_csb_tx_funcs_reset",
    "r_ld_csb_tx_en_wrapper",
    "lb_csb_rx_ind_handler",
    "hci_rec_sync_train_cmd_handler",
    "r_hci_bt_acl_bdaddr_register_hack",
)
CONTROLLER_ARCHIVE = IDF / "components/bt/controller/lib_esp32/esp32/libbtdm_app.a"
OBJDUMP = (TOOLS / "tools/xtensa-esp-elf/esp-14.2.0_20241119"
           / "xtensa-esp-elf/bin/xtensa-esp32-elf-objdump")


def git(repo: Path, *args: str) -> str:
    return subprocess.check_output(["git", "-C", str(repo), *args], text=True).strip()


def verify_inputs(library: Path) -> None:
    if git(BRIDGE, "rev-parse", "HEAD") != BRIDGE_REV:
        raise ValueError("The pinned ESP32 bridge revision is unavailable")
    if git(IDF, "rev-parse", "HEAD") != IDF_REV or git(IDF, "status", "--porcelain"):
        raise ValueError("Use the clean, pinned ESP-IDF 5.5.7 checkout")
    if not (library / "src/drivers/bluetooth/hlink.c").is_file() or \
            git(library, "status", "--porcelain"):
        raise ValueError("Use a clean, committed HOJA library checkout")


def replace_once(path: Path, old: str, new: str) -> None:
    content = path.read_text()
    if content.count(old) != 1:
        raise ValueError(f"Pinned source shape changed: {path.name}")
    path.write_text(content.replace(old, new))


def linked_code_symbol(link_map: str, name: str) -> bool:
    # GNU ld lists discarded sections at address zero too; require an ESP32
    # executable address before crediting the policy's link retention.
    return bool(re.search(rf"^\s+0x4[0-9a-fA-F]{{7}}\s+{re.escape(name)}\s*$",
                          link_map, re.MULTILINE))


def verify_controller_hook_offsets() -> None:
    """Check the two diagnostic table offsets against the pinned archive."""
    disassembly = subprocess.check_output(
        [str(OBJDUMP), "-d", "--disassemble=config_hci_funcs_reset", str(CONTROLLER_ARCHIVE)],
        text=True)
    disassembly += subprocess.check_output(
        [str(OBJDUMP), "-d", "--disassemble=config_lc_funcs_reset", str(CONTROLLER_ARCHIVE)],
        text=True)
    relocations = subprocess.check_output(
        [str(OBJDUMP), "-r", str(CONTROLLER_ARCHIVE)], text=True)
    checks = (
        ("config_hci_funcs_reset", "0x174", "00000018", "r_hci_bt_acl_bdaddr_register_hack"),
        ("config_lc_funcs_reset", "0x2b4", "0000000c", "r_lc_start_hack"),
    )
    for function, table_offset, relocation_offset, hook in checks:
        label = f"<{function}>:"
        section = f"RELOCATION RECORDS FOR [.text.{function}]:"
        if label not in disassembly or section not in relocations:
            raise ValueError(f"Missing pinned controller function: {function}")
        body = disassembly.split(label, 1)[1].split("\n\n", 1)[0]
        records = relocations.split(section, 1)[1].split("\n\n", 1)[0]
        if not re.search(rf"\bs32i\s+[^\n]*,\s*{table_offset}\b", body) or not re.search(
                rf"^{relocation_offset}\s+R_XTENSA_32\s+{hook}$", records, re.MULTILINE):
            raise ValueError(f"Pinned controller hook-table evidence changed: {hook}")


def verify_csb_indication_boundary() -> None:
    """Fingerprint the archive's indication reader, not a raw RF descriptor ABI."""
    disassembly = subprocess.check_output(
        [str(OBJDUMP), "-d", "--disassemble=lb_csb_rx_ind_handler",
         str(CONTROLLER_ARCHIVE)], text=True)
    label = "<lb_csb_rx_ind_handler>:"
    if label not in disassembly:
        raise ValueError("Pinned controller CSB indication handler is missing")
    body = disassembly.split(label, 1)[1].split("\n\n", 1)[0]
    # These are reads from the handler's input pointer (a4 after the initial
    # move), plus its payload offset. They do not identify field meanings,
    # allocation bounds, unwhitened access codes or RF receive timestamps.
    accesses = (("l16ui", "4"), ("l8ui", "6"), ("l32i.n", "8"),
                ("l32i.n", "12"), ("l8ui", "16"), ("l16ui", "18"))
    for instruction, offset in accesses:
        if not re.search(rf"\b{re.escape(instruction)}\s+\w+,\s*a4,\s*{offset}\b", body):
            raise ValueError(f"Pinned CSB indication boundary changed at offset {offset}")
    if not re.search(r"\baddi\s+a7,\s*a4,\s*20\b", body):
        raise ValueError("Pinned CSB indication payload offset changed")


def stage(output: Path, mode: str) -> Path:
    source = output / "source"
    source.mkdir()
    archive = subprocess.check_output(["git", "-C", str(BRIDGE), "archive", "HEAD"])
    with tarfile.open(fileobj=io.BytesIO(archive)) as packed:
        for member in packed.getmembers():
            path = Path(member.name)
            if path.is_absolute() or ".." in path.parts or member.issym() or member.islnk():
                raise ValueError("Unexpected archive path or link")
        packed.extractall(source, filter="data")

    replace_once(source / "CMakeLists.txt",
                 '"${CMAKE_CURRENT_LIST_DIR}/../hoja-device-fw/library/HOJA-LIB-RP2040"',
                 '"$ENV{GCU_HOJA_LIB_PATH}"')
    # ESP-IDF 5.5.7 moved the ESP32 slave initializer into the HAL.
    replace_once(source / "main/link_i2c.c", "i2c_ll_slave_init(dev);",
                 "i2c_hal_slave_init(&hal);")
    if mode == "host-link":
        replace_once(source / "sdkconfig.defaults", "CONFIG_BT_CONTROLLER_ONLY=y",
                     "CONFIG_BT_BLUEDROID_ENABLED=y\n"
                     "CONFIG_BT_CLASSIC_ENABLED=y\nCONFIG_BT_BLE_ENABLED=y")
        main = source / "main/main.c"
        replace_once(main, '#include "esp_bt.h"',
                     '#include "esp_bt.h"\n#include "esp_bt_main.h"')
        replace_once(main, "void app_main(void)\n{",
                     "// Link only: no code path calls this experimental host probe.\n"
                     "void gcu_hybrid_link_probe(void)\n{\n"
                     "    (void)esp_bluedroid_init();\n"
                     "    (void)esp_bluedroid_enable();\n"
                     "    (void)esp_bluedroid_disable();\n"
                     "    (void)esp_bluedroid_deinit();\n}\n\n"
                     "void app_main(void)\n{")
        replace_once(main,
                     '    ESP_LOGI(TAG, "HOJA HCI bridge 0x%04X, link protocol %u", '
                     'BRIDGE_FW_VERSION, HLINK_PROTOCOL_VERSION);',
                     '    ESP_LOGI(TAG, "HOJA HCI bridge 0x%04X, link protocol %u", '
                     'BRIDGE_FW_VERSION, HLINK_PROTOCOL_VERSION);\n'
                     '    ESP_LOGI(TAG, "experimental host link probe %p", '
                     '(void *)gcu_hybrid_link_probe);')
    elif mode == "controller-policy":
        policy = ROOT / "tests/gcu-qualification/ns1-wake"
        for name in ("wake_packets.c", "wake_packets.h", "wake_session.c",
                     "wake_session.h"):
            shutil.copy2(policy / name, source / "main" / name)
        replace_once(source / "main/CMakeLists.txt", '        "link_i2c.c"',
                     '        "link_i2c.c"\n'
                     '        "wake_packets.c"\n'
                     '        "wake_session.c"')
        main = source / "main/main.c"
        replace_once(main, '#include "link_i2c.h"',
                     '#include "link_i2c.h"\n#include "wake_session.h"')
        replace_once(main,
                     '    ESP_LOGI(TAG, "HOJA HCI bridge 0x%04X, link protocol %u", '
                     'BRIDGE_FW_VERSION, HLINK_PROTOCOL_VERSION);',
                     '    ESP_LOGI(TAG, "HOJA HCI bridge 0x%04X, link protocol %u", '
                     'BRIDGE_FW_VERSION, HLINK_PROTOCOL_VERSION);\n'
                     '    ESP_LOGI(TAG, "source-only wake policy link %p rearm %p", '
                     '(void *)ns1_wake_session_phase3, (void *)ns1_wake_session_rearm);')
    elif mode == "controller-probe":
        probe = ROOT / "tests/gcu-qualification/ns1-wake"
        for name in ("esp32_controller_probe.c", "esp32_controller_probe.h"):
            shutil.copy2(probe / name, source / "main" / name)
        replace_once(source / "main/CMakeLists.txt", '        "link_i2c.c"',
                     '        "link_i2c.c"\n'
                     '        "esp32_controller_probe.c"')
        main = source / "main/main.c"
        replace_once(main, '#include "link_i2c.h"',
                     '#include "link_i2c.h"\n#include "esp32_controller_probe.h"')
        replace_once(main, '    _radio_up = true;',
                     '    _radio_up = true;\n    ns1_controller_probe_log();')
        replace_once(main, '            else\n            {\n                uint8_t msg[sizeof(line) + 1];',
                     '            else if(!strcmp(line, "ns1state"))\n'
                     '            {\n'
                     '                ns1_controller_probe_log();\n'
                     '            }\n'
                     '            else\n            {\n                uint8_t msg[sizeof(line) + 1];')
    return source


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", required=True, type=Path,
                        help="new direct child of .git/qualification")
    parser.add_argument("--mode", choices=("host-link", "controller-only",
                                           "controller-policy", "controller-probe"),
                        default="host-link")
    args = parser.parse_args()
    output = args.output.resolve()
    if output.parent != GIT_DIR / "qualification" or output.exists():
        raise ValueError("Output must be a new direct child of .git/qualification")
    library = ROOT / "library/HOJA-LIB-RP2040"
    verify_inputs(library)
    if args.mode == "controller-probe":
        verify_controller_hook_offsets()
        verify_csb_indication_boundary()

    output.mkdir()
    source = stage(output, args.mode)
    build = output / "build"
    env = dict(os.environ, IDF_PATH=str(IDF), IDF_TOOLS_PATH=str(TOOLS),
               GCU_HOJA_LIB_PATH=str(library))
    command = ('source "$1/export.sh" >/dev/null 2>&1 && '
               'python "$1/tools/idf.py" -C "$2" -B "$3" build')
    with (output / "build.log").open("w") as log:
        result = subprocess.run(["/bin/zsh", "-c", command, "gcu", str(IDF),
                                 str(source), str(build)], env=env, cwd=ROOT,
                                stdout=log, stderr=subprocess.STDOUT)
    if result.returncode:
        raise RuntimeError(f"ESP-IDF build failed; inspect {output / 'build.log'}")
    image = build / "hoja_hci_bridge.bin"
    data = image.read_bytes()
    linked_symbols = []
    if args.mode in ("controller-policy", "controller-probe"):
        link_map = (build / "hoja_hci_bridge.map").read_text()
        linked_symbols = [name for name in CONTROLLER_SYMBOLS if re.search(
            rf"0x[0-9a-fA-F]+\s+{re.escape(name)}\b", link_map)]
        if len(linked_symbols) != len(CONTROLLER_SYMBOLS):
            raise RuntimeError("Pinned controller symbol set did not link")
        if args.mode == "controller-policy" and not linked_code_symbol(
                link_map, "ns1_wake_session_rearm"):
            raise RuntimeError("Wake rearm policy did not link")
        if args.mode == "controller-probe" and not re.search(
                r"0x[0-9a-fA-F]+\s+ns1_controller_probe_log\b", link_map):
            raise RuntimeError("Controller-state probe did not link")
        if args.mode == "controller-probe":
            for name, address in (("ld_csb_rx_env", "3ffb8278"),
                                  ("ld_csb_tx_env", "3ffb827c")):
                if not re.search(
                        rf"0x{address}\s+PROVIDE \({name} = 0x{address}\)", link_map):
                    raise RuntimeError(f"ROM controller cell changed: {name}")
            if not re.search(r"\.bss\.r_ip_funcs_p\s+0x[0-9a-fA-F]+\s+0x4\s+[^\n]+\(plf_funcs\.o\)",
                             link_map):
                raise RuntimeError("Controller function-table pointer is not archive BSS")
    purpose = ("isolated nontransmitting controller-state probe; do not flash"
               if args.mode == "controller-probe" else "link-size-only; do not flash")
    staged_sources = [name for name in ("wake_packets.c", "wake_session.c",
                                        "esp32_controller_probe.c")
                      if (source / "main" / name).is_file()]
    receipt = {"purpose": purpose, "mode": args.mode,
               "wake_backend": False,
               "contains_runtime_controller_state_probe": args.mode == "controller-probe",
               "hardware_executed": False,
               "archive_hook_offsets_verified": args.mode == "controller-probe",
               "archive_csb_indication_boundary_verified": args.mode == "controller-probe",
               "linked_controller_symbols": linked_symbols,
               "bridge_revision": BRIDGE_REV,
               "idf": "v5.5.7", "idf_revision": IDF_REV,
               "library_revision": git(library, "rev-parse", "HEAD"),
               "staged_policy_sha256": {
                   name: hashlib.sha256((source / "main" / name).read_bytes()).hexdigest()
                   for name in staged_sources},
               "image_sha256": hashlib.sha256(data).hexdigest(),
               "image_bytes": len(data), "app_partition_bytes": 0x100000,
               "app_partition_free_bytes": 0x100000 - len(data)}
    (output / "receipt.json").write_text(json.dumps(receipt, indent=2) + "\n")
    print(json.dumps(receipt, indent=2))


if __name__ == "__main__":
    main()
