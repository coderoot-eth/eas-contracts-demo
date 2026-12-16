#!/usr/bin/env bash
# Release steps for this demo copy, one step per call, so each key is in scope only for its own step.
#   deploy   DEPLOYER_KEY: deploys DemoCopyOfSchemaRegistryNotEAS, then DemoCopyOfEASNotEAS pointing at it
#            (upstream's unchanged contracts under names that say they are a demo copy)
#   check-key ETHERSCAN_API_KEY: confirms BaseScan accepts the key, before anything is deployed
#   verify   ETHERSCAN_API_KEY: verifies both sources on BaseScan; the release attests only verified code
#   attest   ATTESTER_KEY, COMMIT: attests both runtime code hashes, read from the chain, through the
#            CodeRoot index on the chain's EAS predeploy, in one transaction
#   confirm  read-only: both code hashes are live in the index for the attester
#   record   COMMIT: writes release.json with the UIDs from the mined receipt
#   revoke   ATTESTER_KEY: revokes every record in $OUT/release.json in one multiRevoke on the predeploy
# Always: RPC_URL, OUT (a directory). attest and confirm also take CODEROOT_ATTESTER.
# The demo copy's own contracts are never used for CodeRoot's records: those go to the predeploy.
set -euo pipefail

: "${RPC_URL:?RPC_URL is required}"
: "${OUT:?OUT is required}"
mkdir -p "$OUT"

CHAIN_ID=8453
PREDEPLOY_EAS=0x4200000000000000000000000000000000000021
INDEX=${CODEROOT_INDEX:-0xd688A24e388f12a09c81112C1e3e59a718746Cf3}
# forge verify-contract resolves only files under the project source directory.
export FOUNDRY_SRC=demo/contracts
SRC=demo/contracts/DemoCopy.sol
REG_NAME=DemoCopyOfSchemaRegistryNotEAS
EAS_NAME=DemoCopyOfEASNotEAS
ATTESTED_TOPIC=0x8bf46bf4cfd674fa735a3d63ec1c9ad4153f033c290341f3a588b75685141b35

die() { echo "error: $*" >&2; exit 1; }
chain=$(cast chain-id --rpc-url "$RPC_URL")
[ "$chain" = "$CHAIN_ID" ] || [ "${ALLOW_LOCAL_FORK:-}" = 1 ] || die "RPC answers chain $chain, not $CHAIN_ID"
lc() { tr 'A-F' 'a-f'; }
field() { jq -r "$1" "$OUT/deployment.json"; }
# A load-balanced RPC can answer from a node behind the one that mined a deploy, so a read is retried
# until it returns code.
codehash() {
  local h i
  for i in 1 2 3 4 5 6 7 8 9 10; do
    h=$(cast codehash "$1" --rpc-url "$RPC_URL" 2>/dev/null) || h=
    [[ "$h" =~ ^0x[0-9a-f]{64}$ ]] && [ "$h" != 0xc5d2460186f7233c927e7db2dcc703c0e500b653ca82273b7bfad8045d85a470 ] && { echo "$h"; return; }
    [ "$i" = 10 ] || sleep 3
  done
  die "$1 has no code"
}

case "${1:-}" in
  deploy)
    : "${DEPLOYER_KEY:?DEPLOYER_KEY is required}"
    deployer=$(cast wallet address --private-key "$DEPLOYER_KEY")
    reg=$(forge create "$SRC:$REG_NAME" --rpc-url "$RPC_URL" --private-key "$DEPLOYER_KEY" --broadcast --json)
    reg_addr=$(jq -r .deployedTo <<<"$reg")
    eas=$(forge create "$SRC:$EAS_NAME" --rpc-url "$RPC_URL" --private-key "$DEPLOYER_KEY" --broadcast --json --constructor-args "$reg_addr")
    eas_addr=$(jq -r .deployedTo <<<"$eas")
    [ "$(cast call "$eas_addr" 'getSchemaRegistry()(address)' --rpc-url "$RPC_URL" | lc)" = "$(echo "$reg_addr" | lc)" ] || die "EAS does not point at the registry"
    # Read into variables: a failure inside a command substitution used as an argument would not stop the step.
    reg_hash=$(codehash "$reg_addr")
    eas_hash=$(codehash "$eas_addr")
    jq -n --argjson chainId "$chain" --arg deployer "$deployer" \
      --arg ra "$reg_addr" --arg rh "$reg_hash" --arg rt "$(jq -r .transactionHash <<<"$reg")" \
      --arg ea "$eas_addr" --arg eh "$eas_hash" --arg et "$(jq -r .transactionHash <<<"$eas")" \
      '{chainId:$chainId, deployer:$deployer, contracts:[
         {role:"DemoCopyOfSchemaRegistryNotEAS", address:$ra, codeHash:$rh, deployTx:$rt},
         {role:"DemoCopyOfEASNotEAS", address:$ea, codeHash:$eh, deployTx:$et}]}' > "$OUT/deployment.json"
    echo "deployed $REG_NAME $reg_addr, $EAS_NAME $eas_addr"
    ;;

  check-key)
    : "${ETHERSCAN_API_KEY:?ETHERSCAN_API_KEY is required}"
    r=$(curl -sf -m 30 "https://api.etherscan.io/v2/api?chainid=$CHAIN_ID&module=proxy&action=eth_blockNumber&apikey=$ETHERSCAN_API_KEY") || die "BaseScan API unreachable"
    [[ "$(jq -r '.result // empty' <<<"$r")" =~ ^0x[0-9a-f]+$ ]] || die "BaseScan refused the key: $(jq -r '.result // .message' <<<"$r")"
    echo "BaseScan accepts the key"
    ;;

  verify)
    : "${ETHERSCAN_API_KEY:?ETHERSCAN_API_KEY is required}"
    reg_addr=$(field '.contracts[0].address'); eas_addr=$(field '.contracts[1].address')
    # BaseScan queues verifications; wait up to five minutes for each result.
    forge verify-contract "$reg_addr" "$SRC:$REG_NAME" --chain "$CHAIN_ID" --watch --retries 30 --delay 10
    forge verify-contract "$eas_addr" "$SRC:$EAS_NAME" --chain "$CHAIN_ID" --watch --retries 30 --delay 10 \
      --constructor-args "$(cast abi-encode 'constructor(address)' "$reg_addr")"
    echo "verified $REG_NAME $reg_addr and $EAS_NAME $eas_addr on BaseScan"
    ;;

  attest)
    : "${ATTESTER_KEY:?ATTESTER_KEY is required}"
    : "${COMMIT:?COMMIT is required}"
    : "${CODEROOT_ATTESTER:?CODEROOT_ATTESTER is required}"
    [[ "$COMMIT" =~ ^[0-9a-f]{40}$ ]] || die "COMMIT must be 40 lowercase hex"
    signer=$(cast wallet address --private-key "$ATTESTER_KEY")
    [ "$(echo "$signer" | lc)" = "$(echo "$CODEROOT_ATTESTER" | lc)" ] || die "the attest key is not CODEROOT_ATTESTER"
    schema=$(cast call "$INDEX" 'SCHEMA()(bytes32)' --rpc-url "$RPC_URL")
    reqs=()
    for i in 0 1; do
      addr=$(field ".contracts[$i].address"); want=$(field ".contracts[$i].codeHash")
      [ "$(codehash "$addr")" = "$want" ] || die "$addr code hash differs from deployment.json"
      data=$(cast abi-encode 'f(bytes32,uint256,string,uint64)' "$want" "$chain" "$COMMIT" 0)
      reqs+=("($addr,0,true,0x0000000000000000000000000000000000000000000000000000000000000000,$data,0)")
    done
    arg="[($schema,[$(IFS=,; echo "${reqs[*]}")])]"
    cast send "$PREDEPLOY_EAS" 'multiAttest((bytes32,(address,uint64,bool,bytes32,bytes,uint256)[])[])' "$arg" \
      --rpc-url "$RPC_URL" --private-key "$ATTESTER_KEY" --json | jq '.data // .' > "$OUT/attest-receipt.json"
    [ "$(jq -r .status "$OUT/attest-receipt.json")" = 0x1 ] || die "attest transaction failed: $(jq -c . "$OUT/attest-receipt.json")"
    echo "attested in $(jq -r .transactionHash "$OUT/attest-receipt.json")"
    ;;

  confirm)
    : "${CODEROOT_ATTESTER:?CODEROOT_ATTESTER is required}"
    for i in 0 1; do
      addr=$(field ".contracts[$i].address"); want=$(field ".contracts[$i].codeHash")
      [ "$(codehash "$addr")" = "$want" ] || die "$addr code hash changed"
      live=$(cast call "$INDEX" 'claimsOf(address,address,bytes32)(bool,uint64)' "$CODEROOT_ATTESTER" "$addr" "$want" --rpc-url "$RPC_URL" | head -1)
      [ "$live" = true ] || die "$(field ".contracts[$i].role") is not live in the index"
    done
    echo "both code hashes live in the index"
    ;;

  record)
    : "${COMMIT:?COMMIT is required}"
    r="$OUT/attest-receipt.json"
    uids=$(jq -c --arg t "$ATTESTED_TOPIC" '[.logs[] | select(.topics[0]==$t) | {recipient:("0x"+(.topics[1][26:])), uid:.data[0:66]}]' "$r")
    jq --argjson uids "$uids" --arg commit "$COMMIT" --arg tx "$(jq -r .transactionHash "$r")" \
       --argjson block "$(printf '%d' "$(jq -r .blockNumber "$r")")" \
       --arg index "$INDEX" --arg eas "$PREDEPLOY_EAS" --arg attester "${CODEROOT_ATTESTER:-}" \
       --arg easSchema "$(cast call "$INDEX" 'SCHEMA()(bytes32)' --rpc-url "$RPC_URL")" \
      '. + {schema:"coderoot.contract-release/v1", commit:$commit, index:$index, eas:$eas, easSchema:$easSchema, attester:$attester}
       | .contracts |= map(. as $c | . + {attestTx:$tx, attestBlock:$block,
           uid:(($uids[] | select((.recipient|ascii_downcase) == ($c.address|ascii_downcase)) | .uid) // error("no record for \($c.role)"))})' \
      "$OUT/deployment.json" > "$OUT/release.json"
    echo "wrote $OUT/release.json"
    ;;

  revoke)
    : "${ATTESTER_KEY:?ATTESTER_KEY is required}"
    rel="$OUT/release.json"
    [ -f "$rel" ] || die "$rel is missing"
    signer=$(cast wallet address --private-key "$ATTESTER_KEY")
    [ "$(echo "$signer" | lc)" = "$(jq -r .attester "$rel" | lc)" ] || die "the revoke key is not the release's attester"
    schema=$(jq -r .easSchema "$rel")
    revs=$(jq -r '[.contracts[] | "(\(.uid),0)"] | join(",")' "$rel")
    cast send "$PREDEPLOY_EAS" 'multiRevoke((bytes32,(bytes32,uint256)[])[])' "[($schema,[$revs])]" \
      --rpc-url "$RPC_URL" --private-key "$ATTESTER_KEY" --json | jq '.data // .' > "$OUT/revoke-receipt.json"
    [ "$(jq -r .status "$OUT/revoke-receipt.json")" = 0x1 ] || die "revoke transaction failed: $(jq -c . "$OUT/revoke-receipt.json")"
    echo "revoked in $(jq -r .transactionHash "$OUT/revoke-receipt.json")"
    ;;

  *) die "usage: release.sh check-key|deploy|verify|attest|confirm|record|revoke" ;;
esac
