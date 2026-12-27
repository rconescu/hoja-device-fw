"""Keep the SRAM-only launcher aligned with the protected installed pair."""

import importlib.util
from pathlib import Path
import unittest


script = Path(__file__).resolve().parents[3] / "scripts/test-gcu-sram-standby.py"
spec = importlib.util.spec_from_file_location("gcu_sram_standby", script)
standby = importlib.util.module_from_spec(spec)
spec.loader.exec_module(standby)


class StandbyPreflightTest(unittest.TestCase):
    def test_exact_firmware_pair_gate(self):
        self.assertTrue(standby.qualified_installed_pair(
            {"rp2040": 1798120004, "esp32": "0xB005"}))
        self.assertTrue(standby.qualified_installed_pair(
            {"rp2040": 1798035900, "esp32": "0xB005"}))
        self.assertTrue(standby.qualified_installed_pair(
            {"rp2040": 1798360006, "esp32": "0xB005"}))
        for pair in ((1798120003, "0xB005"), (1798120004, "0xA02C"),
                     (1798120004, "0xb005"), (1798360005, "0xB005"),
                     ("1798120004", "0xB005")):
            self.assertFalse(standby.qualified_installed_pair(
                {"rp2040": pair[0], "esp32": pair[1]}))
        self.assertFalse(standby.qualified_installed_pair({}))


if __name__ == "__main__":
    unittest.main()
