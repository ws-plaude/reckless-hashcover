#!/usr/bin/env python3
"""Check the vendored SDK against the Reckless commit it was captured from."""

import argparse
import hashlib
import subprocess
from pathlib import Path

RECKLESS_COMMIT = "4fbf026a5d29c547f58ead3e012df772dadb9892"
SDK = Path(__file__).resolve().parent.parent / "sdk"


def public_files(reckless_repo, worktree):
    tree = ["ls-files"] if worktree else ["ls-tree", "-r", "--name-only", RECKLESS_COMMIT]
    listing = subprocess.check_output(
        ["git", "-C", str(reckless_repo), *tree, "src/interfaces/"],
        text=True,
    )
    headers = {path for path in listing.splitlines() if path.endswith(".h")}
    return headers | {"src/theme/Palette.h", "src/theme/Palette.cpp"}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("reckless_repo", type=Path)
    parser.add_argument("--worktree", action="store_true", help="review only: compare the Reckless working tree, not the pinned commit")
    args = parser.parse_args()
    reckless_repo = args.reckless_repo.resolve()

    sums = {}
    for entry in (SDK / "SHA256SUMS").read_text().splitlines():
        expected_hash, path = entry.split("  ", 1)
        if path in sums:
            raise SystemExit(f"duplicate SDK path: {path}")
        sums[path] = expected_hash

    vendored = {
        str(path.relative_to(SDK / "include"))
        for path in (SDK / "include").rglob("*")
        if path.is_file()
    }
    expected = public_files(reckless_repo, args.worktree)
    if set(sums) != expected or vendored != expected:
        raise SystemExit("SDK must contain exactly the public SDK files of the captured commit")

    for path, expected_hash in sums.items():
        source = (reckless_repo / path).read_bytes() if args.worktree else subprocess.check_output(["git", "-C", str(reckless_repo), "show", f"{RECKLESS_COMMIT}:{path}"])
        if hashlib.sha256(source).hexdigest() != expected_hash:
            raise SystemExit(f"checksum differs from the captured commit: {path}")
        if (SDK / "include" / path).read_bytes() != source:
            raise SystemExit(f"vendored file differs from the captured commit: {path}")
    print(f"{len(sums)} SDK files match Reckless {'working tree' if args.worktree else RECKLESS_COMMIT}")


if __name__ == "__main__":
    main()
