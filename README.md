# Reckless hashcover plugin

A standalone Reckless plugin for mr() accounts: the hashcover fork's P2MR outputs, whose
leaves spend with secp256k1, MuSig2 or SHRINCS signatures. It builds against a vendored
snapshot of Reckless's public plugin SDK under `sdk/` and ships as one importable
`.reckless` bundle; the host needs no change.

## What it does

- A creation wizard composes a bwk-bup policy (a MuSig2 primary leaf and its backups, each
  labelled by the failure it covers) and opens a bwk account over its descriptor, with the
  account's stores in the plugin's private storage (`Host::storage`).
- The plugin keeps its own signers: BIP-377 over QR first (a Kern-style device, driven
  through the host's QR display and the plugin's own camera scan), and hot keys whose
  mnemonics stay in plugin storage. USB signers are refused for mr() accounts.
- SHRINCS keys are issued by the signers over QR by prefix, addresses are verified on the
  device, MuSig2 spends use the device's BIP-377 nonce cache session when it advertises one
  and two rounds otherwise, and the wallet is registered on a device that asks for it.
- The account follows its Electrum server and starts the connection again when it drops,
  as the host does for its own accounts.

## Layout

```text
reckless-hashcover/
  CMakeLists.txt               # SDK, qontrol and the Rust crate
  src/
    CMakeLists.txt             # the plugin library and its bundle
    *.cpp, *.h                 # the Qt module
    hashcover.json             # build-time metadata, packaged into manifest.json
    exports.map                # keeps every symbol but the Qt plugin entry points local
    i18n/
      reckless_en.lang
      reckless_fr.lang
  rust/                        # the reckless-hashcover crate, a cxx bridge and a staticlib
  nix/                         # the pinned static Qt 6.6.3 toolchain and the package
  scripts/
    build_rust.py              # builds the crate and copies out its cxx bridge
    bundle.py                  # packages the built library as a bundle
    verify_sdk.py              # checks sdk/ against its Reckless commit
  sdk/                         # vendored Reckless public plugin SDK, see sdk/README.md
```

## Dependencies

The crate depends on bwk (with its `musig` and `hashcover` features), bip377 and the
hashcover fork of rust-miniscript by path, as siblings of this repository:

```text
../bwk
../bip377-shrincs
../rust-miniscript
```

qontrol's headers come from `lib/qontrol` when present, otherwise from the commit Reckless
pins (`dfc65d1`), fetched at configure time.

## Build

Build with the same Qt version and a compatible compiler as the Reckless host:

```bash
cmake -S . -B build-local -DCMAKE_BUILD_TYPE=Release
cmake --build build-local -j
```

Or `just build-local`. The build writes `build-local/hashcover.reckless`, a ZIP holding
`manifest.json`, `payload/libhashcover.so` and the `reckless_<locale>.lang` catalogs. Its
compatibility (plugin IID, target, Qt version) is read from the built library and checked
against the SDK's `RECKLESS_IPlugin_IID`. `just install <dir>` copies the bundle out; import
it from Reckless's Settings plugin area.

`nix build .#linux` (or `just build`) builds the bundle reproducibly at
`result/hashcover.reckless`, against the same pinned static Qt 6.6.3 as the Reckless release
build. The flake lays the sibling checkouts out next to this repository from inputs pinned
to their local commits (`flake.lock`), vendors the crate's dependencies from
`rust/Cargo.lock` and the pinned qontrol, and builds offline.

The library links its own Rust staticlib and the system's OpenSSL. Every symbol but the Qt
plugin entry points stays local, so the plugin's bwk never meets the host's; Qt, qontrol
and the SDK resolve against the host at load time.

## Tests

`just test` runs the crate's fmt, clippy and tests. The hashcover-node tests broadcast and
mine P2MR spends on the hashcover fork of Bitcoin Core: set `HASHCOVER_BITCOIND` to its
`bitcoind` (see bwk's CLAUDE.md for the build). They find electrs at
`rust/tests/bin/electrs_0_9_11`, a link into the sibling bwk checkout, and run from `rust/`.

`just lint` runs clang-format and clang-tidy on the Qt module.
