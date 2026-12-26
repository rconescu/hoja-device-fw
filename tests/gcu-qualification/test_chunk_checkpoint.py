"""Real Git fixture checks for the read-only development checkpoint gate."""

from __future__ import annotations

import importlib.util
from pathlib import Path
import subprocess
import tempfile
import unittest


SCRIPT = Path(__file__).resolve().parents[2] / "scripts/gcu-checkpoint.py"
SPEC = importlib.util.spec_from_file_location("gcu_checkpoint", SCRIPT)
assert SPEC and SPEC.loader
checkpoint = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(checkpoint)


def run(*args: str) -> str:
    result = subprocess.run(args, text=True, capture_output=True, check=True)
    return result.stdout.strip()


class CheckpointTests(unittest.TestCase):
    def setUp(self) -> None:
        self.temp = tempfile.TemporaryDirectory(prefix="gcu-checkpoint-")
        self.addCleanup(self.temp.cleanup)
        self.base = Path(self.temp.name)
        self.device_origin = self.base / "device.git"
        self.library_origin = self.base / "library.git"
        self.root = self.base / "device"
        library_source = self.base / "library-source"
        for bare in (self.device_origin, self.library_origin):
            run("git", "init", "--bare", str(bare))
            run("git", "--git-dir", str(bare), "symbolic-ref", "HEAD", "refs/heads/gcu-v1-enhancements")
        run("git", "init", "-b", "gcu-v1-enhancements", str(library_source))
        self._identity(library_source)
        (library_source / "README.md").write_text("library\n")
        run("git", "-C", str(library_source), "add", "README.md")
        run("git", "-C", str(library_source), "commit", "-qm", "library")
        run("git", "-C", str(library_source), "remote", "add", "origin", str(self.library_origin))
        run("git", "-C", str(library_source), "push", "-q", "origin", "gcu-v1-enhancements")

        run("git", "init", "-b", "gcu-v1-enhancements", str(self.root))
        self._identity(self.root)
        run("git", "-C", str(self.root), "-c", "protocol.file.allow=always", "submodule", "add", "-q", str(self.library_origin), checkpoint.LIBRARY_PATH)
        (self.root / ".gitignore").write_text("/GCU-R4K-Local/\n")
        (self.root / "GCU-R4K-Local").mkdir()
        run("git", "-C", str(self.root), "add", ".")
        run("git", "-C", str(self.root), "commit", "-qm", "device")
        run("git", "-C", str(self.root), "remote", "add", "origin", str(self.device_origin))
        run("git", "-C", str(self.root), "push", "-q", "origin", "gcu-v1-enhancements")

    @staticmethod
    def _identity(repo: Path) -> None:
        run("git", "-C", str(repo), "config", "user.name", "Checkpoint Test")
        run("git", "-C", str(repo), "config", "user.email", "checkpoint@example.invalid")

    def inspect(self) -> tuple[str, str]:
        return checkpoint.inspect_pair(self.root, str(self.device_origin), str(self.library_origin))

    def test_synced_clean_pair_passes(self) -> None:
        device, library = self.inspect()
        self.assertEqual(len(device), 40)
        self.assertEqual(len(library), 40)

    def test_extra_remote_branch_fails(self) -> None:
        run("git", "-C", str(self.root), "push", "-q", "origin", "HEAD:refs/heads/extra")
        with self.assertRaisesRegex(checkpoint.CheckpointError, "extra branches"):
            self.inspect()

    def test_wrong_remote_default_fails(self) -> None:
        run("git", "--git-dir", str(self.device_origin), "symbolic-ref", "HEAD", "refs/heads/missing")
        with self.assertRaisesRegex(checkpoint.CheckpointError, "default branch"):
            self.inspect()

    def test_extra_local_branch_fails(self) -> None:
        run("git", "-C", str(self.root), "branch", "scratch")
        with self.assertRaisesRegex(checkpoint.CheckpointError, "local branches"):
            self.inspect()

    def test_unpushed_commit_fails(self) -> None:
        (self.root / "README.md").write_text("new commit\n")
        run("git", "-C", str(self.root), "add", "README.md")
        run("git", "-C", str(self.root), "commit", "-qm", "local only")
        with self.assertRaisesRegex(checkpoint.CheckpointError, "divergent commit"):
            self.inspect()

    def test_dirty_library_fails(self) -> None:
        (self.root / checkpoint.LIBRARY_PATH / "README.md").write_text("modified\n")
        with self.assertRaisesRegex(checkpoint.CheckpointError, "working tree changes"):
            self.inspect()

    def test_tracked_private_file_fails(self) -> None:
        private = self.root / "GCU-R4K-Local/private.txt"
        private.parent.mkdir(exist_ok=True)
        private.write_text("fixture\n")
        run("git", "-C", str(self.root), "add", "-f", "GCU-R4K-Local/private.txt")
        run("git", "-C", str(self.root), "commit", "-qm", "tracked private fixture")
        run("git", "-C", str(self.root), "push", "-q", "origin", "gcu-v1-enhancements")
        with self.assertRaisesRegex(checkpoint.CheckpointError, "owner-private"):
            self.inspect()


if __name__ == "__main__":
    unittest.main()
