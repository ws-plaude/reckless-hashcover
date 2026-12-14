"""Builds the reckless-hashcover staticlib and copies out the bridge cxx-build generated.

Usage: build_rust.py <manifest> <cargo target dir> <output dir> [cargo flags...]
Writes <output dir>/hashcover/lib.rs.h and <output dir>/rust/cxx.h. The bridge's C++ side
is compiled into the staticlib already. The bridge is taken from the out dir cargo reports
for this build: a target dir holds one per build configuration, and cxx-build rewrites a
header only when it changes, so no mtime tells which one is current.
"""

import json
import os
import shutil
import subprocess
import sys
from pathlib import Path

PACKAGE = "reckless-hashcover"


def main():
    manifest, target, output = sys.argv[1], sys.argv[2], Path(sys.argv[3])
    command = [
        "cargo", "build", "--release", "--locked", "--message-format=json-render-diagnostics",
        "--manifest-path", manifest, *sys.argv[4:],
    ]
    env = dict(os.environ, CARGO_TARGET_DIR=target)
    result = subprocess.run(command, env=env, stdout=subprocess.PIPE, text=True)
    if result.returncode != 0:
        raise SystemExit(f"cargo build failed with {result.returncode}")
    out_dirs = []
    for line in result.stdout.splitlines():
        message = json.loads(line)
        if message.get("reason") != "build-script-executed":
            continue
        package = message["package_id"]
        if f"#{PACKAGE}@" in package or package.startswith(f"{PACKAGE} "):
            out_dirs.append(Path(message["out_dir"]))
    if len(out_dirs) != 1:
        raise SystemExit(f"expected one build script run of {PACKAGE}, cargo reported {len(out_dirs)}")
    bridge = out_dirs[0] / "cxxbridge"
    header = bridge / "include" / PACKAGE / "src" / "lib.rs.h"
    runtime = bridge / "include" / "rust" / "cxx.h"
    (output / "hashcover").mkdir(parents=True, exist_ok=True)
    (output / "rust").mkdir(parents=True, exist_ok=True)
    shutil.copyfile(header, output / "hashcover" / "lib.rs.h")
    shutil.copyfile(runtime, output / "rust" / "cxx.h")


if __name__ == "__main__":
    main()
