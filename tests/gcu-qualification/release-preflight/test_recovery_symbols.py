"""Exercise the build's recovery-entry gate with linked ARM ELF variants."""

from pathlib import Path
import subprocess
import tempfile
import unittest


ROOT = Path(__file__).resolve().parents[3]
GATE = ROOT / "scripts/gcu-check-recovery-symbols.py"
NAMES = (
    "hoja_init", "boot_init", "sys_hal_bootloader", "sys_hal_rom_bootloader",
    "sys_hal_reboot", "_gamepad_config_command", "transport_usb_init",
)


class RecoverySymbolsTest(unittest.TestCase):
    def test_linked_entry_points_required_in_application_flash(self):
        with tempfile.TemporaryDirectory() as directory:
            work = Path(directory)
            source = work / "recovery.c"
            source.write_text("\n".join(f"void {name}(void) {{}}" for name in NAMES))
            valid = work / "valid.elf"
            subprocess.run(("arm-none-eabi-gcc", "-mcpu=cortex-m0plus", "-mthumb",
                            "-nostdlib", "-Wl,-Ttext=0x10008000",
                            "-Wl,-e,hoja_init", str(source), "-o", str(valid)),
                           check=True, capture_output=True)
            self.assertEqual(subprocess.run(("python3", str(GATE), str(valid)),
                                            capture_output=True).returncode, 0)

            missing = work / "missing.elf"
            subprocess.run(("arm-none-eabi-objcopy",
                            "--strip-symbol=sys_hal_rom_bootloader", str(valid),
                            str(missing)), check=True, capture_output=True)
            rejected = subprocess.run(("python3", str(GATE), str(missing)),
                                      capture_output=True, text=True)
            self.assertNotEqual(rejected.returncode, 0)
            self.assertIn("sys_hal_rom_bootloader", rejected.stderr)

            misplaced = work / "misplaced.elf"
            subprocess.run(("arm-none-eabi-gcc", "-mcpu=cortex-m0plus", "-mthumb",
                            "-nostdlib", "-Wl,-Ttext=0x10000000",
                            "-Wl,-e,hoja_init", str(source), "-o", str(misplaced)),
                           check=True, capture_output=True)
            rejected = subprocess.run(("python3", str(GATE), str(misplaced)),
                                      capture_output=True, text=True)
            self.assertNotEqual(rejected.returncode, 0)
            self.assertIn("outside_app", rejected.stderr)


if __name__ == "__main__":
    unittest.main()
