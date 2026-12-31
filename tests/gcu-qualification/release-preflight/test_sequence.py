"""Fault injection for the actual transition ordering, without hardware writes."""

import importlib.util
from pathlib import Path
import unittest


def module(name, filename):
    path = Path(__file__).resolve().parents[3] / "scripts" / filename
    spec = importlib.util.spec_from_file_location(name, path)
    loaded = importlib.util.module_from_spec(spec)
    import sys
    sys.modules[name] = loaded
    spec.loader.exec_module(loaded)
    return loaded


PLAN = module("gcu_plan", "gcu-release-plan.py")
SEQUENCE = module("gcu_sequence", "gcu-update-sequence.py")


def pair(name, rp, radio):
    return {"name": name, "rp2040": {"image": {"sha256": rp}},
            "esp32": {"segments": [{"image": {"sha256": item}} for item in radio]}}


MANIFEST = {"hardware": "GCU-R4K", "pairs": [
    pair("source", "a", ("b", "c", "d")),
    pair("target", "e", ("f", "g", "h")),
    pair("rp-only", "i", ("f", "g", "h")),
]}


class FakeBackend:
    def __init__(self, fail=None):
        self.calls = []
        self.fail = fail

    def call(self, name):
        self.calls.append(name)
        if self.fail == name:
            if name == "write:esp32":
                raise KeyboardInterrupt("simulated interrupted radio transfer")
            raise RuntimeError("simulated interruption")

    def read_pair(self, name):
        self.call("read:" + name)
        return {"pair": name, "settings": b"unchanged"}

    def save_private_backup(self, snapshot):
        self.call("backup")
        return snapshot["settings"]

    def save_optional_records(self, backup, source, names):
        self.call("optional-backup")

    def require_optional_records_unchanged(self, names):
        self.call("optional-unchanged")

    def verify_both_rom_routes(self):
        self.call("recovery")

    def require_no_host_record(self):
        self.call("host-absent")

    def require_source_unchanged(self, name, snapshot):
        self.call("source-unchanged")

    def enter_and_probe_esp32_rom(self):
        self.call("esp-rom")

    def enter_and_probe_rp2040_rom(self):
        self.call("rp-rom")

    def confirm_processor_write(self, processor, target):
        self.call("confirm:" + processor)

    def write_and_verify_esp32(self, target):
        self.call("write:esp32")

    def write_and_verify_rp2040(self, target):
        self.call("write:rp2040")

    def require_configuration_unchanged(self, backup, target):
        self.call("config-unchanged")

    def print_physical_acceptance_plan(self):
        self.call("acceptance")


class SequenceTests(unittest.TestCase):
    def plan(self, start="source", end="target"):
        return PLAN.transition_plan(MANIFEST, start, end)

    def test_two_processor_install_requires_recovery_and_individual_consent(self):
        backend = FakeBackend()
        result = SEQUENCE.run_transition(self.plan(), backend)
        self.assertEqual(backend.calls, ["read:source", "backup", "recovery", "source-unchanged",
                         "esp-rom", "confirm:esp32", "write:esp32", "rp-rom",
                         "confirm:rp2040", "write:rp2040", "read:target",
                         "config-unchanged", "acceptance"])
        self.assertTrue(result["radio_written"] and result["rp2040_written"])

    def test_write_failure_guidance_keeps_booting_controller_closed(self):
        for stage in ("esp32-write", "rp2040-write"):
            with self.subTest(stage=stage):
                recovery = SEQUENCE._failure_action(self.plan(), stage, stage == "rp2040-write")
                self.assertIn("closed-case", recovery)
                self.assertIn("nonbooting controller", recovery)
                self.assertNotIn("SW14", recovery)
                self.assertNotIn("SW15", recovery)
                self.assertNotIn("SW16", recovery)

    def test_unchanged_processor_is_not_written(self):
        backend = FakeBackend()
        SEQUENCE.run_transition(self.plan("target", "rp-only"), backend)
        self.assertNotIn("write:esp32", backend.calls)
        self.assertIn("write:rp2040", backend.calls)
        backend = FakeBackend()
        SEQUENCE.run_transition(self.plan("target", "target"), backend)
        self.assertFalse(any(call.startswith("write:") for call in backend.calls))

    def test_declared_optional_records_are_backed_up_before_rom_or_write(self):
        manifest = {"hardware": MANIFEST["hardware"], "pairs": [dict(pair) for pair in MANIFEST["pairs"]]}
        for pair in manifest["pairs"]:
            pair["optional_records"] = ["rgb-v1", "turbo-v1", "sequence-v1"] if pair["name"] == "source" else []
            if pair["name"] == "target":
                pair["record_id_count"] = 11
        plan = PLAN.transition_plan(manifest, "source", "target")
        self.assertIn("receipt validation", SEQUENCE._failure_action(
            plan, "rp2040-consent", False))
        backend = FakeBackend()
        SEQUENCE.run_transition(plan, backend)
        self.assertLess(backend.calls.index("optional-backup"), backend.calls.index("recovery"))
        self.assertLess(backend.calls.index("optional-unchanged"), backend.calls.index("write:esp32"))
        manifest["pairs"][0]["optional_records"] = ["rgb-v2", "turbo-v1", "sequence-v1"]
        v2_plan = PLAN.transition_plan(manifest, "source", "target")
        SEQUENCE.run_transition(v2_plan, FakeBackend())
        for failure in ("optional-backup", "optional-unchanged"):
            backend = FakeBackend(fail=failure)
            with self.assertRaises(SEQUENCE.TransitionFailure):
                SEQUENCE.run_transition(plan, backend)
            self.assertFalse(any(call.startswith("write:") for call in backend.calls))

    def test_common_optional_records_are_checked_again_after_install(self):
        manifest = {"hardware": MANIFEST["hardware"], "pairs": [dict(pair) for pair in MANIFEST["pairs"]]}
        manifest["pairs"][0]["optional_records"] = ["rgb-v2", "turbo-v1", "sequence-v1"]
        manifest["pairs"][1]["optional_records"] = ["turbo-v1", "sequence-v1"]
        plan = PLAN.transition_plan(manifest, "source", "target")
        backend = FakeBackend()
        SEQUENCE.run_transition(plan, backend)
        self.assertEqual(backend.calls.count("optional-unchanged"), 2)
        self.assertEqual(backend.calls[-3:], ["config-unchanged", "optional-unchanged", "acceptance"])

        class ChangedAfterWrite(FakeBackend):
            def require_optional_records_unchanged(self, names):
                self.call("optional-unchanged")
                if self.calls.count("optional-unchanged") == 2:
                    raise ValueError("optional record changed")

        backend = ChangedAfterWrite()
        with self.assertRaises(SEQUENCE.TransitionFailure) as caught:
            SEQUENCE.run_transition(plan, backend)
        self.assertEqual(caught.exception.stage, "configuration")
        self.assertIn("optional record changed", caught.exception.cause)
        self.assertEqual(backend.calls[-1], "optional-unchanged")

    def test_host_database_plan_is_rejected_even_if_planner_was_bypassed(self):
        for field in ("source_optional_records", "target_optional_records"):
            plan = self.plan()
            plan[field] = ["hosts-v1"]
            backend = FakeBackend()
            with self.subTest(field=field), self.assertRaisesRegex(ValueError, "Host database"):
                SEQUENCE.run_transition(plan, backend)
            self.assertEqual(backend.calls, [])

    def test_first_host_record_requires_rom_absence_before_write(self):
        manifest = {"hardware": "GCU-R4K", "pairs": [
            pair("source", "a", ("b", "c", "d")),
            pair("target", "e", ("b", "c", "d")),
        ]}
        manifest["pairs"][1].update(optional_records=["hosts-v1"], record_id_count=11)
        plan = PLAN.transition_plan(manifest, "source", "target")
        backend = FakeBackend()
        SEQUENCE.run_transition(plan, backend)
        self.assertLess(backend.calls.index("recovery"), backend.calls.index("host-absent"))
        self.assertLess(backend.calls.index("host-absent"), backend.calls.index("write:rp2040"))
        self.assertNotIn("write:esp32", backend.calls)
        backend = FakeBackend(fail="host-absent")
        with self.assertRaises(SEQUENCE.TransitionFailure) as caught:
            SEQUENCE.run_transition(plan, backend)
        self.assertEqual(caught.exception.stage, "recovery")
        self.assertFalse(any(call.startswith("write:") for call in backend.calls))
        for field, value in (("host_introduction_only", False),
                             ("radio_write_required", True),
                             ("target_record_id_count", 9),
                             ("source_optional_records", ["hosts-v1"])):
            forged = {**plan, field: value}
            backend = FakeBackend()
            with self.subTest(field=field), self.assertRaisesRegex(ValueError, "Host database"):
                SEQUENCE.run_transition(forged, backend)
            self.assertEqual(backend.calls, [])

    def test_tampered_target_record_capacity_stops_before_usb(self):
        plan = self.plan()
        plan["source_optional_records"] = ["turbo-v1", "sequence-v1"]
        plan["target_record_id_count"] = 9
        backend = FakeBackend()
        with self.assertRaisesRegex(ValueError, "record ID capacity"):
            SEQUENCE.run_transition(plan, backend)
        self.assertEqual(backend.calls, [])

    def test_every_failure_stops_without_retry_or_implicit_rollback(self):
        baseline = FakeBackend()
        SEQUENCE.run_transition(self.plan(), baseline)
        for failure in baseline.calls[:-1]:
            with self.subTest(failure=failure):
                backend = FakeBackend(fail=failure)
                with self.assertRaises(SEQUENCE.TransitionFailure) as caught:
                    SEQUENCE.run_transition(self.plan(), backend)
                self.assertEqual(backend.calls, baseline.calls[:baseline.calls.index(failure) + 1])
                self.assertTrue(caught.exception.recovery)
                if failure.startswith("confirm:"):
                    self.assertEqual(caught.exception.stage, failure.removeprefix("confirm:") + "-consent")
                    if failure == "confirm:rp2040":
                        self.assertIn("radio write completed", caught.exception.recovery)
                    else:
                        self.assertIn("No processor write", caught.exception.recovery)
                    if failure == "confirm:esp32":
                        self.assertIn("receipt validation", caught.exception.recovery)
                if failure == "rp-rom":
                    self.assertIn("radio write completed", caught.exception.recovery)
                if failure == "write:esp32":
                    self.assertIn("flash may be partial", caught.exception.recovery)
                    self.assertNotIn("No flash write was requested", caught.exception.recovery)
                if failure == "write:rp2040":
                    self.assertIn("flash may be partial", caught.exception.recovery)
                    self.assertNotIn("No flash write was requested", caught.exception.recovery)

    def test_tampered_target_optional_records_stop_before_usb(self):
        for records in (["sequence-v1", "turbo-v1"], ["rgb-v1", "rgb-v2"], ["unknown"]):
            plan = self.plan()
            plan["target_optional_records"] = records
            backend = FakeBackend()
            with self.subTest(records=records), self.assertRaisesRegex(ValueError, "target optional"):
                SEQUENCE.run_transition(plan, backend)
            self.assertEqual(backend.calls, [])

    def test_tampered_plan_is_rejected_before_any_backend_call(self):
        plan = self.plan()
        plan["steps"].insert(1, {"stage": "rp2040-write", "action": "unauthorized"})
        backend = FakeBackend()
        with self.assertRaisesRegex(ValueError, "stage order"):
            SEQUENCE.run_transition(plan, backend)
        self.assertEqual(backend.calls, [])


if __name__ == "__main__":
    unittest.main()
