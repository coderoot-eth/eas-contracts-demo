// SPDX-License-Identifier: MIT
pragma solidity 0.8.29;

import {EAS} from "../../contracts/EAS.sol";
import {ISchemaRegistry} from "../../contracts/ISchemaRegistry.sol";
import {SchemaRegistry} from "../../contracts/SchemaRegistry.sol";

/// NOT EAS. A demo copy of EAS's SchemaRegistry, built from upstream's unchanged source, deployed by
/// coderoot-eth/eas-contracts-demo to demonstrate contract release attestation. EAS's own
/// deployments are listed in https://github.com/ethereum-attestation-service/eas-contracts.
contract DemoCopyOfSchemaRegistryNotEAS is SchemaRegistry {}

/// NOT EAS. A demo copy of EAS's EAS contract, built from upstream's unchanged source, deployed by
/// coderoot-eth/eas-contracts-demo to demonstrate contract release attestation. Do not attest on it:
/// EAS's own deployments are listed in https://github.com/ethereum-attestation-service/eas-contracts.
contract DemoCopyOfEASNotEAS is EAS {
    constructor(ISchemaRegistry registry) EAS(registry) {}
}
