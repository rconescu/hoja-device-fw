"""Exercise the release budget gate with a linked map shape and rejection cases."""

import importlib.util
from pathlib import Path
import sys
import unittest


SOURCE = Path(__file__).resolve().parents[3] / "scripts/check-gcu-resource-budget.py"
spec = importlib.util.spec_from_file_location("gcu_resource_budget", SOURCE)
budget = importlib.util.module_from_spec(spec)
sys.modules[spec.name] = budget
spec.loader.exec_module(budget)

MAP = """Memory Configuration
FLASH 0x10000000 0x000ef000 xr
RAM 0x20000000 0x00040000 xrw
SCRATCH_X 0x20040000 0x00001000 xrw
SCRATCH_Y 0x20041000 0x00001000 xrw
.data 0x200000e0 0x000036c0
.bss 0x20003800 0x0001c6cc
.heap 0x2001fecc 0x00000800
.stack1_dummy 0x20040000 0x00000800
.stack_dummy 0x20041000 0x00000800
"""


class ResourceBudgetTests(unittest.TestCase):
    def test_reviewed_map_counts_linked_high_water_and_scratch_stacks(self):
        result = budget.measure(MAP, bytes(500_000))
        self.assertEqual(result["flash_capacity"], 0xEF000)
        self.assertEqual(result["linked_ram_bytes"], 0x206CC)
        self.assertEqual(result["scratch_stack_bytes"],
                         {"SCRATCH_X": 2048, "SCRATCH_Y": 2048})
        budget.check(result)

    def test_overbudget_and_incomplete_map_fail_closed(self):
        with self.assertRaisesRegex(ValueError, "FLASH region"):
            budget.measure(MAP, bytes(0xEF001))
        with self.assertRaisesRegex(ValueError, "Linked RAM"):
            budget.check(budget.measure(MAP.replace("0x0001c6cc", "0x00034c00"),
                                        bytes(500_000)))
        with self.assertRaisesRegex(ValueError, "scratch stacks"):
            budget.measure(MAP.replace(".stack_dummy 0x20041000 0x00000800\n", ""),
                           bytes(500_000))
        with self.assertRaisesRegex(ValueError, "scratch-bank stack"):
            budget.check(budget.measure(MAP.replace(".stack1_dummy 0x20040000 0x00000800",
                                                    ".stack1_dummy 0x20040000 0x00000400"),
                                        bytes(500_000)))


if __name__ == "__main__":
    unittest.main()
