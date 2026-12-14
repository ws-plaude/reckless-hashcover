# Reckless plugin SDK snapshot

`include/src/` holds Reckless's public plugin SDK, copied unchanged from Reckless commit
`4fbf026a5d29c547f58ead3e012df772dadb9892`: every header under `src/interfaces/` (with
`backend/`) plus `src/theme/Palette.h`, which `interfaces/theme.h` includes, and its
implementation `src/theme/Palette.cpp`. These files include only each other, Qt and the
C++ standard library; no generated Rust/CXX header of the host is needed. The build uses
only this snapshot, never a Reckless checkout.

The snapshot targets `dev.reckless.IPlugin/1.0`; the bundle's manifest IID is read from
the built library and checked against this snapshot's `RECKLESS_IPlugin_IID`.

The plugin links no SDK implementation. Out-of-line SDK functions, moc metadata of the
interface classes, qontrol and Qt are provided by the Reckless host at load time.
`Palette.cpp` is part of the closure for Windows import discovery only; this plugin builds
for Linux and never compiles it.

`SHA256SUMS` lists every file. From the repository root,
`python3 scripts/verify_sdk.py /path/to/reckless` (or `just verify-sdk /path/to/reckless`)
checks that the snapshot holds exactly those files of that commit, byte for byte.
`--worktree` compares a Reckless working tree instead, for reviewing an uncommitted host
change only; it does not verify the pinned commit.

To move to a newer Reckless ABI, copy the same file set from the new commit, update
`SHA256SUMS`, the commit in `scripts/verify_sdk.py` and this file, then rebuild.
