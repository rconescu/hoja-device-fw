"""Guarded firmware-pair transition shared by simulated and physical backends.

This module never opens USB or flash by itself. A backend supplies those actions.
Failures stop at the exact stage; there is no automatic rollback or retry.
"""

from dataclasses import dataclass


@dataclass(frozen=True)
class TransitionFailure(Exception):
    stage: str
    recovery: str
    cause: str

    def __str__(self):
        return f"{self.stage}: {self.cause}. {self.recovery}"


def _failure_action(plan, stage, radio_written):
    if stage == "esp32-write":
        return ("The ESP32 write was attempted and its flash may be partial. Keep the private backup. "
                "If the RP2040 boots, use its closed-case ESP32 ROM path to restore the complete source radio image. "
                "Then verify both source firmware versions before retrying. Reserve independent hardware recovery "
                "for a nonbooting controller. Do not resume blindly.")
    if stage == "rp2040-write":
        return ("The RP2040 write was attempted and its flash may be partial. If the application still boots, "
                "restore the source RP2040 image through the closed-case updater or software-entered BOOTSEL ROM. "
                "If the radio changed, restore its source image too. Reserve independent hardware "
                "recovery for a nonbooting controller. Verify the complete source pair and private configuration.")
    if radio_written and stage in ("rp2040-rom", "rp2040-consent"):
        return ("The radio write completed but the RP2040 write did not. The pair may be incompatible. "
                "If the RP2040 boots, use the closed-case ESP32 ROM path to restore the source radio image; then "
                "verify the complete source pair before normal use.")
    for entry in plan["on_failure"]:
        if entry["after"] == stage:
            return entry["action"]
    if stage in ("esp32-rom", "rp2040-rom", "recovery"):
        return "No flash write was requested at this stage. Exit ROM mode and verify the source pair."
    if stage in ("esp32-consent", "rp2040-consent"):
        return ("Prewrite confirmation or receipt validation stopped. No processor write was "
                "requested; exit update mode and verify the source pair before reviewing the cause.")
    if stage in ("versions", "configuration", "acceptance"):
        return "Stop using this pair. Use the standalone recovery kit and the private backup; do not retry blindly."
    return "No flash write was requested at this stage. Verify the original pair before retrying."


def run_transition(plan, backend):
    """Perform one authorized attempt; backend methods must raise on incomplete evidence.

    The backend's confirmation method is called immediately before *each* write.
    In particular, an ESP32 write cannot imply permission for the RP2040 write.
    """
    if plan.get("schema") != 1 or plan.get("hardware") != "GCU-R4K":
        raise ValueError("Unsupported transition plan")
    optional = plan.get("source_optional_records", [])
    target_optional = plan.get("target_optional_records", [])
    if not isinstance(optional, list) or optional != [name for name in ("hosts-v1", "rgb-v1", "rgb-v2", "turbo-v1", "sequence-v1")
                                                      if name in optional] or \
            ("rgb-v1" in optional and "rgb-v2" in optional):
        raise ValueError("Invalid optional-record plan")
    if not isinstance(target_optional, list) or target_optional != [
            name for name in ("hosts-v1", "rgb-v1", "rgb-v2", "turbo-v1", "sequence-v1")
            if name in target_optional] or \
            ("rgb-v1" in target_optional and "rgb-v2" in target_optional):
        raise ValueError("Invalid target optional-record plan")
    introduces_hosts = "hosts-v1" not in optional and "hosts-v1" in target_optional
    host_introduction_only = (introduces_hosts and plan.get("radio_write_required") is False and
                              plan.get("rp2040_write_required") is True and
                              plan.get("reinstall_requested") is False and
                              plan.get("target_record_id_count") == 11)
    if ("hosts-v1" in optional or "hosts-v1" in target_optional or
            plan.get("host_introduction_only", False)) and \
            (not host_introduction_only or plan.get("host_introduction_only") is not True):
        raise ValueError("Host database backup/restore is not qualified for this transition")
    target_count = plan.get("target_record_id_count")
    if type(target_count) is not int or target_count not in (9, 10, 11) or \
            ("sequence-v1" in optional and target_count < 11) or \
            ("turbo-v1" in optional and target_count < 10) or \
            ("sequence-v1" in target_optional and target_count < 11) or \
            ("turbo-v1" in target_optional and target_count < 10):
        raise ValueError("Target record ID capacity cannot preserve optional records")
    stages = [entry["stage"] for entry in plan["steps"]]
    expected = ["identify", "backup", "recovery"]
    if plan["radio_write_required"]:
        expected += ["esp32-rom", "esp32-write"]
    if plan["rp2040_write_required"]:
        expected += ["rp2040-rom", "rp2040-write"]
    expected += ["versions", "configuration", "acceptance"]
    if stages != expected:
        raise ValueError("Transition plan has an unexpected stage order")

    current = "identify"
    radio_written = False
    try:
        source = backend.read_pair(plan["from"])
        current = "backup"
        backup = backend.save_private_backup(source)
        if optional:
            backend.save_optional_records(backup, source, optional)
        current = "recovery"
        backend.verify_both_rom_routes()
        if host_introduction_only:
            backend.require_no_host_record()
        backend.require_source_unchanged(plan["from"], source)
        if optional:
            backend.require_optional_records_unchanged(optional)
        if plan["radio_write_required"]:
            current = "esp32-rom"
            backend.enter_and_probe_esp32_rom()
            current = "esp32-consent"
            backend.confirm_processor_write("esp32", plan["to"])
            current = "esp32-write"
            backend.write_and_verify_esp32(plan["to"])
            radio_written = True
        if plan["rp2040_write_required"]:
            current = "rp2040-rom"
            backend.enter_and_probe_rp2040_rom()
            current = "rp2040-consent"
            backend.confirm_processor_write("rp2040", plan["to"])
            current = "rp2040-write"
            backend.write_and_verify_rp2040(plan["to"])
        current = "versions"
        target = backend.read_pair(plan["to"])
        current = "configuration"
        backend.require_configuration_unchanged(backup, target)
        # A target that still exposes an optional record must return the same
        # value captured before the transition. Older targets cannot read a
        # record they do not implement; their raw sectors remain in the
        # separately verified private top-flash backup.
        common_optional = [name for name in optional if name in target_optional]
        if common_optional:
            backend.require_optional_records_unchanged(common_optional)
        current = "acceptance"
        backend.print_physical_acceptance_plan()
        return {"from": plan["from"], "to": plan["to"],
                "radio_written": plan["radio_write_required"],
                "rp2040_written": plan["rp2040_write_required"]}
    except (Exception, KeyboardInterrupt) as error:
        raise TransitionFailure(current, _failure_action(plan, current, radio_written), str(error)) from error
