#!/usr/bin/env python3
"""Read-only, reproducible firmware source scope against pinned checkpoints."""

from pathlib import Path
import subprocess


ROOT = Path(__file__).resolve().parent.parent
SOURCES = (
    ("Device", ROOT, ("rp2040/",), "baa99ab", "9085ea1"),
    ("Library", ROOT / "library/HOJA-LIB-RP2040", ("src/", "include/"),
     "faf3cad", "1993ebf"),
)
SUFFIXES = {".c", ".cc", ".cpp", ".h", ".hpp", ".S", ".s"}


def git(repo, *args):
    return subprocess.run(["git", "-C", str(repo), *args], check=True,
                          stdout=subprocess.PIPE).stdout


def included(path, prefixes):
    return path.startswith(prefixes) and Path(path).suffix in SUFFIXES


def measure(repo, prefixes, base):
    names = [name.decode() for name in git(
        repo, "ls-tree", "-r", "-z", "--name-only", base, "--", *prefixes
    ).split(b"\0") if name]
    names = [name for name in names if included(name, prefixes)]
    baseline_lines = sum(len(git(repo, "show", f"{base}:{name}").splitlines())
                         for name in names)
    changes = [row for row in git(
        repo, "diff", "--numstat", "--no-renames", "-z", base, "HEAD",
        "--", *prefixes
    ).split(b"\0") if row]
    changes = [row.split(b"\t", 2) for row in changes]
    changes = [row for row in changes if len(row) == 3 and
               included(row[2].decode(), prefixes)]
    if any(row[0] == b"-" or row[1] == b"-" for row in changes):
        raise ValueError("Binary production source cannot be counted as lines")
    return (len(names), baseline_lines, len(changes),
            sum(int(row[0]) for row in changes),
            sum(int(row[1]) for row in changes))


def row(label, values):
    files, lines, changed, added, deleted = values
    return (f"| {label} | {files:,} / {lines:,} | {changed:,} "
            f"({changed / files * 100:.2f}%) | {added:,} / {deleted:,} | "
            f"{(added + deleted) / lines * 100:.2f}% |")


def main():
    print("| Comparison | Baseline files / lines | Changed files | "
          "Added / deleted lines | Churn / baseline lines |")
    print("| --- | ---: | ---: | ---: | ---: |")
    for checkpoint, title in ((0, "manufacturer"), (1, "installed")):
        total = [0] * 5
        for label, repo, prefixes, manufacturer, installed in SOURCES:
            base = (manufacturer, installed)[checkpoint]
            values = measure(repo, prefixes, base)
            print(row(f"{label} vs {title} `{base}`", values))
            total = [a + b for a, b in zip(total, values)]
        print(row(f"Combined vs {title}", total))


if __name__ == "__main__":
    main()
