# Releasing, checking and revoking through CodeRoot

Our demo copy of EAS's contracts is released through CodeRoot. CI deploys upstream's
`SchemaRegistry` and `EAS` to Base mainnet as `DemoCopyOfSchemaRegistryNotEAS` and
`DemoCopyOfEASNotEAS`, verifies their source on BaseScan, and attests each contract's runtime code hash on the EAS predeploy, through
the CodeRoot index. A consumer reads a contract's code from the chain and checks its hash is live in
the index before it calls it. A revoke makes the next check refuse that address.

This demo attests from a CI attester key. In the product, CI deploys and submits, a person approves
in the CodeRoot queue, and only CodeRoot attests.

## Adopting it

The release is three added files: [`demo/contracts/DemoCopy.sol`](demo/contracts/DemoCopy.sol),
[`demo/release.sh`](demo/release.sh) and [`.github/workflows/release.yml`](.github/workflows/release.yml). Upstream's contracts and build are
unchanged. The workflow runs by hand or on a tag `v*`, in the `base-mainnet` environment:

| step | key in scope | does |
|---|---|---|
| deploy | `DEPLOYER_KEY` | builds upstream's sources with Foundry and deploys `DemoCopyOfSchemaRegistryNotEAS`, then `DemoCopyOfEASNotEAS` pointing at it |
| verify | `ETHERSCAN_API_KEY` | verifies both sources on BaseScan; a failure stops the release before anything is attested |
| attest | `ATTESTER_KEY` | one `multiAttest` on the EAS predeploy: each runtime code hash, read from the chain, with the chain id and commit, the contract as recipient, indexed by the CodeRoot index |
| confirm | none | reads each code hash back from the index as live for the attester |
| record | none | writes `release.json`: addresses, code hashes, EAS record UIDs |

A second job, holding no key, builds the CodeRoot submission from `release.json`.

To adopt it in another repository: copy the three files, create the environment with a deployer and an
attester key and a BaseScan API key, and set `CODEROOT_ATTESTER` to the attester's address.

## Checking it

[`demo/consumer.sh`](demo/consumer.sh), run by [`.github/workflows/consumer.yml`](.github/workflows/consumer.yml)
with a release run's ID, holds no key. For each contract in that run's `release.json` it:

1. reads the contract's code from the chain and hashes it
2. requires that hash to equal the release's
3. asks the CodeRoot index whether that hash is live for the attester

| verdict | meaning | exit |
|---|---|--:|
| `verified` | the code at the address is the released code, and its record is live | 0 |
| `revoked` | the record was revoked | 1 |
| `unregistered` | no live record, or the code differs from the release | 2 |

A chain that cannot be read stops the check with exit 3 and never counts as a verdict. The demo
consumer takes the attester from the release record. A real consumer pins the attester it trusts,
as CodeRoot verify does.

## Revoking it

[`.github/workflows/revoke.yml`](.github/workflows/revoke.yml) revokes one release run's records from
the attester key in one `multiRevoke`. The index clears each code hash, and the next consumer check
reads `revoked` and refuses those addresses.

## Gas

Measured on Base mainnet for release run
[49847549349](https://github.com/coderoot-eth/eas-contracts-demo/actions/runs/49847549349):

| transaction | gas | fee on Base mainnet |
|---|--:|--:|
| [deploy `DemoCopyOfSchemaRegistryNotEAS`](https://basescan.org/tx/0xe901f2adc4f23591abdd4516b6c00cd8913b38933d6db1915c1633d9887c1644) | 622,291 | 0.0000041 ETH |
| [deploy `DemoCopyOfEASNotEAS`](https://basescan.org/tx/0x685ad571ef408b3fa336b1836c4dd7e1c74383feaef50380acc46cec41819b9d) | 4,078,188 | 0.0000255 ETH |
| [attest both code hashes](https://basescan.org/tx/0x9bdb698b7fdbea6ce80b85d750699d65f4b2ffca43d3d15eee2b0d53c2bf6649) (one `multiAttest`, two records) | 729,757 | 0.0000045 ETH |
| [revoke both](https://basescan.org/tx/0x8bea914081a4ca7168320d82247269f740b82b0ac821222f244c16c013b95df7) (one `multiRevoke`) | 146,934 | 0.0000009 ETH |

The attest is about 365,000 gas per record. A consumer's check only reads, so it costs nothing.
Fees depend on Base's gas price at the time.
