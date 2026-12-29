"""Optional exact-package closed-case resume trial using synthetic flash and data."""

import hashlib
import importlib.util
import os
from pathlib import Path
import sys
import unittest
from unittest.mock import patch

from test_pair_resume_flow import ResumeFlowTests


ROOT = Path(__file__).resolve().parents[3]


def load(name, path):
    spec = importlib.util.spec_from_file_location(name, path)
    module = importlib.util.module_from_spec(spec)
    sys.modules[name] = module
    spec.loader.exec_module(module)
    return module


class PackagedResumeTests(unittest.TestCase):
    def test_exact_package_executes_synthetic_resume_without_hardware(self):
        selected = os.environ.get("GCU_INSTALLER_PACKAGE")
        if not selected:
            self.skipTest("Set GCU_INSTALLER_PACKAGE for exact owner-local package qualification")
        package = Path(selected).resolve(strict=True)
        self.assertEqual(package.parent, ROOT / "GCU-R4K-Local")
        paths = set()
        for line in (package / "SHA256SUMS").read_text(encoding="ascii").splitlines():
            digest, relative = line.split("  ", 1)
            self.assertNotIn(relative, paths)
            paths.add(relative)
            path = package / relative
            self.assertFalse(path.is_symlink())
            self.assertEqual(hashlib.sha256(path.read_bytes()).hexdigest(), digest)
        self.assertIn("tools/gcu-unified-installer.py", paths)
        self.assertIn("tools/gcu-pair-resume-receipt.py", paths)
        packaged = load("gcu_exact_packaged_resume", package / "tools/gcu-unified-installer.py")
        receipt = load("gcu_exact_packaged_receipt", package / "tools/gcu-pair-resume-receipt.py")
        fixture = ResumeFlowTests("test_complete_resume_verifies_target_and_private_config")
        fixture.setUp()
        try:
            backend = object.__new__(packaged.PhysicalBackend)
            backend.__dict__.update(fixture.backend.__dict__)
            with patch.dict(sys.modules, fixture.modules), \
                 patch.object(packaged, "sibling", side_effect=lambda name, _:
                     receipt if name == "gcu-pair-resume-receipt.py" else fixture.updater), \
                 patch("builtins.input", return_value="RESUME RP2040 target"):
                backend.resume_rp2040(fixture.plan)
            fixture.link.write_app.assert_called_once_with(fixture.app)
            fixture.link.reboot.assert_called_once()
            fixture.backend.require_configuration_unchanged.assert_called_once()
        finally:
            fixture.doCleanups()


if __name__ == "__main__":
    unittest.main()
