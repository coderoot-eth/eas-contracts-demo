# Notice

This repository is our demo copy of EAS's contracts:
[ethereum-attestation-service/eas-contracts](https://github.com/ethereum-attestation-service/eas-contracts)
at commit `3683c3ec9383091eebd6f183e67b485e09a53dd7` (the commit of the published 1.9.0), used under
its MIT license. The first commit on `main` is that commit's tree, unchanged. `LICENSE` is upstream's,
unchanged.

It is an unofficial demo, released through CodeRoot to show contract release attestation. It is not
published, reviewed or endorsed by the Ethereum Attestation Service. The official contracts are
EAS's own deployments.

## Changes from upstream

Every upstream file is unchanged except `README.md`, which has a disclaimer added at the top.

Added files:

| file | what it does |
|---|---|
| `NOTICE.md` | this file |
| `CODEROOT.md` | how this copy is released, checked and revoked, with the gas of each step |
| `demo/contracts/DemoCopy.sol` | `DemoCopyOfSchemaRegistryNotEAS` and `DemoCopyOfEASNotEAS`: upstream's unchanged `SchemaRegistry` and `EAS` under names that say they are a demo copy |
| `demo/release.sh` | the release steps: deploy both demo copies, verify their source on BaseScan, attest both runtime code hashes through the CodeRoot index, confirm, record, and revoke |
| `.github/workflows/release.yml` | runs those steps on Base mainnet from CI and builds the CodeRoot submission |
| `demo/consumer.sh` | a consumer's check before calling: each contract's code hash, read from the chain, must be live in the CodeRoot index |
| `.github/workflows/consumer.yml` | runs that check, holding no key, against one release run's record |
| `.github/workflows/revoke.yml` | revokes one release run's records from the attester key |

## The demo deployment

- Base mainnet only, deployed from this repository's CI with a throwaway key.
- Its addresses appear only in this repository and the demo. Only the schemas the demo needs are
  registered on it, and nobody else attests on it.
- Its contracts are named `DemoCopyOfSchemaRegistryNotEAS` and `DemoCopyOfEASNotEAS`, and their source
  is verified on BaseScan under those names before anything is attested. The EIP-712 domain name
  inside `EAS` stays upstream's `"EAS"`; signatures still bind to this copy's own address.
- CodeRoot's own records are attestations on the EAS predeploy on Base mainnet
  (`0x4200000000000000000000000000000000000021`), never on this copy.
