"""The installer plan cannot silently omit a changed processor or recovery stage."""

import importlib.util
from pathlib import Path
import unittest

SOURCE = Path(__file__).resolve().parents[3] / "scripts/gcu-release-plan.py"
SPEC = importlib.util.spec_from_file_location("gcu_release_plan", SOURCE)
PLAN = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(PLAN)


def pair(name, rp, radio):
    return {"name": name, "rp2040": {"image": {"sha256": rp}},
            "esp32": {"segments": [{"image": {"sha256": item}} for item in radio]}}


class PlanTests(unittest.TestCase):
    def setUp(self):
        self.manifest = {"hardware": "GCU-R4K", "pairs": [
            pair("original", "a", ("b", "c", "d")),
            pair("candidate", "e", ("f", "g", "h")),
            pair("rp-only", "i", ("f", "g", "h")),
        ]}

    def stages(self, source, target):
        return [step["stage"] for step in PLAN.transition_plan(self.manifest, source, target)["steps"]]

    def test_two_processor_order_and_recovery(self):
        plan = PLAN.transition_plan(self.manifest, "original", "candidate")
        stages = [step["stage"] for step in plan["steps"]]
        self.assertLess(stages.index("esp32-write"), stages.index("rp2040-write"))
        self.assertEqual([step["after"] for step in plan["on_failure"]],
                         ["esp32-write", "rp2040-write"])
        self.assertNotIn("esp32-recovery", stages)
        self.assertNotIn("rp2040-recovery", stages)
        self.assertLess(stages.index("backup"), stages.index("esp32-write"))

    def test_booting_controller_plan_uses_software_rom_routes(self):
        plan = PLAN.transition_plan(self.manifest, "original", "candidate")
        actions = " ".join(step["action"] for step in plan["steps"])
        self.assertIn("software-entered BOOTSEL", actions)
        self.assertIn("ALTFLASH USB command", actions)
        self.assertIn("running application", actions)
        self.assertNotIn("SW14", actions)
        self.assertNotIn("SW15", actions)
        self.assertNotIn("SW16", actions)
        self.assertNotIn("RAM-only RP2040 helper", actions)
        self.assertNotIn("verify both application-independent", actions)

    def test_rp_only_skips_radio_write(self):
        stages = self.stages("candidate", "rp-only")
        self.assertNotIn("esp32-write", stages)
        self.assertIn("rp2040-write", stages)

    def test_same_pair_has_no_write(self):
        plan = PLAN.transition_plan(self.manifest, "candidate", "candidate")
        self.assertFalse(plan["rp2040_write_required"] or plan["radio_write_required"])
        self.assertFalse(plan["reinstall_requested"])
        self.assertEqual(plan["on_failure"], [])
        self.assertFalse(plan["automatic_execution_available"])

    def test_explicit_same_pair_reinstall_plans_both_writes_and_recovery(self):
        plan = PLAN.transition_plan(self.manifest, "candidate", "candidate", reinstall=True)
        stages = [step["stage"] for step in plan["steps"]]
        self.assertTrue(plan["reinstall_requested"])
        self.assertTrue(plan["rp2040_write_required"] and plan["radio_write_required"])
        self.assertLess(stages.index("esp32-write"), stages.index("rp2040-write"))
        self.assertEqual([step["after"] for step in plan["on_failure"]],
                         ["esp32-write", "rp2040-write"])
        self.assertFalse(plan["automatic_execution_available"])
        with self.assertRaisesRegex(ValueError, "Reinstall requires the same"):
            PLAN.transition_plan(self.manifest, "original", "candidate", reinstall=True)

    def test_reinstall_interruption_tracks_each_processor_even_with_same_hashes(self):
        plan = PLAN.interrupted_recovery_plan(
            self.manifest, "candidate", "candidate", "rp2040-write", reinstall=True)
        self.assertTrue(plan["reinstall_requested"])
        self.assertTrue(plan["esp32_may_need_restore"])
        self.assertTrue(plan["rp2040_may_need_restore"])
        self.assertFalse(plan["automatic_resume_available"] or
                         plan["automatic_rollback_available"])
        with self.assertRaisesRegex(ValueError, "distinct pairs or explicitly"):
            PLAN.interrupted_recovery_plan(self.manifest, "candidate", "candidate",
                                           "rp2040-write")

    def test_host_record_gate_also_blocks_same_pair_reinstall(self):
        self.manifest["pairs"][1]["optional_records"] = ["hosts-v1"]
        with self.assertRaisesRegex(ValueError, "Host database"):
            PLAN.transition_plan(self.manifest, "candidate", "candidate", reinstall=True)

    def test_unknown_pair_is_rejected(self):
        with self.assertRaises(ValueError):
            PLAN.transition_plan(self.manifest, "missing", "candidate")

    def test_host_database_pair_cannot_be_installed_or_rolled_back_without_backup(self):
        self.manifest["pairs"][1]["optional_records"] = ["hosts-v1"]
        for source, target in (("original", "candidate"), ("candidate", "original")):
            with self.subTest(source=source), self.assertRaisesRegex(ValueError, "Host database"):
                PLAN.transition_plan(self.manifest, source, target)

    def test_rp_only_first_host_record_is_planned_with_fresh_rom_guard(self):
        self.manifest["pairs"][2]["optional_records"] = ["hosts-v1"]
        self.manifest["pairs"][2]["record_id_count"] = 11
        plan = PLAN.transition_plan(self.manifest, "candidate", "rp-only")
        self.assertTrue(plan["host_introduction_only"])
        self.assertFalse(plan["radio_write_required"])
        self.assertIn("Reject any existing or torn host record",
                      next(step["action"] for step in plan["steps"]
                           if step["stage"] == "recovery"))
        self.assertEqual([step["stage"] for step in plan["steps"]
                          if step["stage"].endswith("write")], ["rp2040-write"])
        for change in ({"record_id_count": 9}, {"record_id_count": 10}):
            self.manifest["pairs"][2].update(change)
            with self.assertRaisesRegex(ValueError, "Host database"):
                PLAN.transition_plan(self.manifest, "candidate", "rp-only")
        self.manifest["pairs"][2]["record_id_count"] = 11
        with self.assertRaisesRegex(ValueError, "Host database"):
            PLAN.transition_plan(self.manifest, "rp-only", "candidate")

    def test_optional_record_downgrade_requires_target_capacity(self):
        self.manifest["pairs"][1]["optional_records"] = ["turbo-v1", "sequence-v1"]
        with self.assertRaisesRegex(ValueError, "record ID capacity"):
            PLAN.transition_plan(self.manifest, "candidate", "original")
        self.manifest["pairs"][0]["record_id_count"] = 11
        plan = PLAN.transition_plan(self.manifest, "candidate", "original")
        self.assertEqual(plan["target_record_id_count"], 11)
        self.manifest["pairs"][0]["record_id_count"] = True
        with self.assertRaisesRegex(ValueError, "record ID capacity"):
            PLAN.transition_plan(self.manifest, "candidate", "original")

    def test_interrupted_recovery_plan_tracks_each_processor_at_risk(self):
        cases = (("recovery", False, False), ("esp32-consent", False, False),
                 ("esp32-write", True, False), ("rp2040-rom", True, False),
                 ("rp2040-consent", True, False), ("rp2040-write", True, True),
                 ("versions", True, True))
        for stage, radio, rp in cases:
            with self.subTest(stage=stage):
                plan = PLAN.interrupted_recovery_plan(self.manifest, "original", "candidate", stage)
                self.assertEqual((plan["esp32_may_need_restore"],
                                  plan["rp2040_may_need_restore"]), (radio, rp))
                self.assertFalse(plan["automatic_resume_available"] or
                                 plan["automatic_rollback_available"])
                self.assertEqual(bool(plan["source_esp32_segments"]), radio)
                self.assertEqual(plan["source_rp2040_image"] is not None, rp)
                if radio or rp:
                    self.assertIn("closed-case", " ".join(plan["steps"]))
        with self.assertRaisesRegex(ValueError, "not in this pair"):
            PLAN.interrupted_recovery_plan(self.manifest, "candidate", "rp-only", "esp32-write")

    def test_host_database_recovery_plan_remains_gated(self):
        self.manifest["pairs"][1]["optional_records"] = ["hosts-v1"]
        plan = PLAN.interrupted_recovery_plan(self.manifest, "original", "candidate", "rp2040-write")
        self.assertTrue(plan["private_host_record_gate"])
        self.assertFalse(plan["automatic_rollback_available"])


if __name__ == "__main__":
    unittest.main()
