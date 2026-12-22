# Reckless hashcover plugin

Reckless plugin for `mr()` accounts: P2MR outputs ([BIP-360](https://github.com/bitcoin/bips/blob/master/bip-0360.mediawiki))
with MuSig2, secp256k1 and SHRINCS spending paths ([hashcover](https://hashcover.org)).
Ships as one `.reckless` bundle and loads on an unmodified Reckless.

## Related work

- [bwk `signing_rework_hashcover`](https://github.com/bwk-bitcoin/bwk/tree/signing_rework_hashcover):
  `hashcover` feature: `mr()` accounts, SHRINCS keys and key table, PSBT fields, signing,
  bwk-bup backup leaves.
- [rust-miniscript `hashcover`](https://github.com/pythcoiner/rust-miniscript/tree/hashcover):
  `mr()`, `shrincs()`, `multi_shrincs()`.
- [bip377 `shrincs`](https://github.com/pythcoiner/bip377/tree/shrincs): BIP-377 codec with
  the SHRINCS messages.
- [Kern `shrincs`](https://github.com/pythcoiner/Kern/tree/shrincs): hardware signer, stateful
  SHRINCS.
- [libwally-core `p2mr_descriptors`](https://github.com/pythcoiner/libwally-core/tree/p2mr_descriptors):
  P2MR and `mr()` descriptors, used by Kern.
- [Reckless `4fbf026`](https://github.com/bwk-bitcoin/reckless/tree/4fbf026a5d29c547f58ead3e012df772dadb9892):
  the host this plugin targets.
- [bitcoin-hashcover `p2mr-checkshrincs`](https://github.com/bitcoin-hashcover/bitcoin/tree/p2mr-checkshrincs):
  Bitcoin Core with P2MR and SHRINCS, for regtest.

Draft BIPs:

- [Hashcover descriptors](https://github.com/pythcoiner/bips/blob/hashcover/bip-hashcover-descriptors.md):
  adds SHRINCS keys to jeanpablojp's
  [`mr()` descriptors BIP](https://github.com/jeanpablojp/bips/blob/mr-descriptors/bip-mr.mediawiki)
- [Hashcover PSBT fields](https://github.com/pythcoiner/bips/blob/hashcover/bip-hashcover-psbt.md)
- [Deterministic SHRINCS keys](https://github.com/pythcoiner/bips/blob/hashcover/bip-shrincs-keys.md)
- [SHRINCS in BIP-377](https://github.com/pythcoiner/bips/blob/377_bbqr/bip-shrincs-signing.md)
- [Bitcoin user policy](https://github.com/pythcoiner/bips/blob/bup/bip-bup.md)

## Account structure

Example: A and B 2-of-2, or B alone after 10 blocks.

In `tr()`:

```text
tr(musig(A,B),                               key path: primary
 +- and_v(v:pk(B),older(10))                 recovery
 +- multi_a(2,A,B)                           backup: MuSig2 fails
)
```

The same account in `mr()`. `QA`, `QB`, `QB'` are SHRINCS keys.

```text
mr(                                          no key path
 +- pk(musig(A,B))                           primary
 +- and_v(v:pk(B),older(10))                 recovery
 +- multi_a(2,A,B)                           backup: MuSig2 fails
 +- and_v(v:shrincs(QA),pk(musig(A,B)))      backup: secp256k1 broken
 +- and_v(v:shrincs(QB),pk(musig(A,B)))
 +- and_v(v:shrincs(QA),pk(B))               backup: both
 +- and_v(v:shrincs(QB),pk(A))
 +- and_v(v:shrincs(QB'),                    recovery backup: secp256k1 broken
          and_v(v:pk(B),older(10)))
)
```

One SHRINCS signature per leaf: a SHRINCS signature is expensive, so a multisig leaf gets
one SHRINCS-wrapped copy per signer instead of requiring every signer's SHRINCS signature.
In a "both" leaf the SHRINCS signer's own secp256k1 key is left out: against an outside
attacker its SHRINCS signature covers it, the other keys still sign with secp256k1.

The primary leaf is the shallowest, so the cheapest. Backups sit deeper, under the same
locktime as the leaf they back.

Keys of one signer:

```text
seed -- BIP-32 ------> [fp/87'/c'/a'/R]xpub/<z;z+1>/*     secp256k1, z = leaf zone
     -- hash only ---> [fp/87'/c'/a'/R/leg/i]             SHRINCS, shrincs([fp/87'/c'/a'/R]<0;1>/*)
```

SHRINCS keys can't be derived from the descriptor: each signer issues them, and the account
stores them in its key table, keyed by (signer, leg, index). An address is revealed once
every signer's key for it is in the table.

Signing:

| Signer             | SHRINCS signature | Fee sized for |
|--------------------|-------------------|---------------|
| QR device (Kern)   | stateful          | 4619 B        |
| plugin hot key     | stateless         | 5777 B        |
| USB                | refused for `mr()` |              |

Spends try the primary leaf first, then the backups. The SHRINCS signature is collected
before any MuSig2 round.

## Build

```bash
cmake -S . -B build-local -DCMAKE_BUILD_TYPE=Release
cmake --build build-local -j
```

Writes `build-local/hashcover.reckless`; import it from Reckless's plugin settings. Build
with the host's Qt version. `nix build .#linux` builds it reproducibly against the pinned
static Qt.

Expects `bwk`, `bip377-shrincs` and `rust-miniscript` checked out next to this repository.
`sdk/` is a copy of Reckless's plugin SDK at `4fbf026`; `scripts/verify_sdk.py` checks it.

## Tests

`just test` runs the Rust checks and tests, `just lint` the C++ ones. The regtest tests
need `HASHCOVER_BITCOIND` set to a bitcoin-hashcover `bitcoind`.
