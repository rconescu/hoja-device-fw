#!/usr/bin/env python3
"""Read-only, fail-closed hygiene gate for a completed GCU development chunk."""

from __future__ import annotations

import argparse
import hashlib
from pathlib import Path
import re
import subprocess
import sys


BRANCH = "gcu-v1-enhancements"
DEVICE_ORIGIN = "git@github.com:rconescu/hoja-device-fw.git"
LIBRARY_ORIGIN = "git@github.com:rconescu/HOJA-LIB-RP2040.git"
LIBRARY_PATH = "library/HOJA-LIB-RP2040"
ARCHIVES = {
    "device-pre.bundle": "0961681f84981467969aec7edb1cc9960c6573900aacc692f2f616be165037a5",
    "library-pre.bundle": "e1a918eb12d71ccd6e6bc0e65ff6217a4708930fc8a5ff5af22031b0c8e290cc",
}


class CheckpointError(RuntimeError):
    pass


def git(repo: Path, *args: str) -> str:
    result = subprocess.run(
        ["git", "-C", str(repo), *args], text=True, capture_output=True,
        check=False, timeout=30,
    )
    if result.returncode:
        raise CheckpointError(f"{repo.name}: git {' '.join(args)} failed: {result.stderr.strip()}")
    return result.stdout.strip()


def inspect_repo(repo: Path, expected_origin: str) -> str:
    if git(repo, "symbolic-ref", "--quiet", "--short", "HEAD") != BRANCH:
        raise CheckpointError(f"{repo.name}: checkout is not on {BRANCH}")
    if git(repo, "remote", "get-url", "--push", "origin") != expected_origin:
        raise CheckpointError(f"{repo.name}: personal origin push URL changed")
    branches = git(repo, "for-each-ref", "--format=%(refname:short)", "refs/heads").splitlines()
    if branches != [BRANCH]:
        raise CheckpointError(f"{repo.name}: local branches are {branches!r}")
    worktrees = git(repo, "worktree", "list", "--porcelain").splitlines()
    if sum(line.startswith("worktree ") for line in worktrees) != 1:
        raise CheckpointError(f"{repo.name}: redundant local worktree remains")
    if git(repo, "status", "--porcelain=v1", "--ignore-submodules=none"):
        raise CheckpointError(f"{repo.name}: tracked or untracked working tree changes remain")

    head = git(repo, "rev-parse", "HEAD")
    remote = git(repo, "ls-remote", "--heads", "origin").splitlines()
    if remote != [f"{head}\trefs/heads/{BRANCH}"]:
        raise CheckpointError(f"{repo.name}: origin has extra branches or a divergent commit")
    remote_head = git(repo, "ls-remote", "--symref", "origin", "HEAD").splitlines()
    if remote_head != [f"ref: refs/heads/{BRANCH}\tHEAD", f"{head}\tHEAD"]:
        raise CheckpointError(f"{repo.name}: origin default branch or commit is not canonical")
    return head


def inspect_pair(root: Path, device_origin: str, library_origin: str) -> tuple[str, str]:
    library = root / LIBRARY_PATH
    device_head = inspect_repo(root, device_origin)
    library_head = inspect_repo(library, library_origin)
    gitlink = git(root, "ls-tree", "HEAD", LIBRARY_PATH)
    if gitlink != f"160000 commit {library_head}\t{LIBRARY_PATH}":
        raise CheckpointError("device commit does not pin the checked-out library commit")
    if git(root, "ls-files", "GCU-R4K-Local"):
        raise CheckpointError("owner-private recovery or device data is tracked")
    ignored = subprocess.run(
        ["git", "-C", str(root), "check-ignore", "-q", "GCU-R4K-Local"], check=False
    )
    if ignored.returncode:
        raise CheckpointError("GCU-R4K-Local is not ignored")
    return device_head, library_head


def verify_private(root: Path) -> None:
    archive = root / "GCU-R4K-Local/Branch-Archives/reconciliation-20261226"
    for name, expected in ARCHIVES.items():
        path = archive / name
        with path.open("rb") as stream:
            digest = hashlib.file_digest(stream, "sha256").hexdigest()
        if digest != expected:
            raise CheckpointError(f"{name}: SHA-256 mismatch")
        repository = root if name.startswith("device") else root / LIBRARY_PATH
        git(repository, "bundle", "verify", str(path))
    launcher = root / "GCU-R4K-Local/GCU-R4K-Recovery/tools/launch.py"
    python = root / "GCU-R4K-Local/GCU-R4K-Recovery/runtime/bin/python3.13"
    result = subprocess.run(
        [str(python), "-E", "-s", "-B", str(launcher), "--verify-only"],
        text=True, capture_output=True, check=False, timeout=120,
    )
    if result.returncode or not re.search(r"Verified [1-9][0-9]* recovery kit files\.", result.stdout):
        raise CheckpointError(f"owner recovery kit verification failed: {result.stderr.strip()}")


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--full", action="store_true", help="also verify private bundles and recovery kit")
    args = parser.parse_args()
    root = Path(__file__).resolve().parent.parent
    try:
        device, library = inspect_pair(root, DEVICE_ORIGIN, LIBRARY_ORIGIN)
        if args.full:
            verify_private(root)
    except (CheckpointError, OSError, subprocess.TimeoutExpired) as exc:
        print(f"FAIL: {exc}", file=sys.stderr)
        return 1
    print(f"PASS: device {device}, library {library}; one clean synchronized branch each")
    if args.full:
        print("PASS: archived branch bundles and owner recovery kit verified")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
