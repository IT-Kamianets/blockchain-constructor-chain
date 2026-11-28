#!/usr/bin/env bash
# Turns a synced full node into a validator of a running network.
#
#   deploy/scripts/create-validator.sh <moniker> <chain-id> <self-delegation, e.g. 1000000udemo>
#
# The operator key must hold the self-delegation and the fees. Wait until the
# node has caught up (catching_up: false in `demod status`) before running it.
#
# Environment: BIN=demod, NODE_HOME=~/.demo, KEY=validator, KEYRING=file,
#   NODE=tcp://localhost:26657, FEES=50000udemo
set -euo pipefail

MONIKER=${1:?moniker}
CHAIN_ID=${2:?chain id}
AMOUNT=${3:?self-delegation}
BIN=${BIN:-demod}
NODE_HOME=${NODE_HOME:-$HOME/.demo}
KEY=${KEY:-validator}
KEYRING=${KEYRING:-file}
NODE=${NODE:-tcp://localhost:26657}
FEES=${FEES:-50000udemo}

if [ "$("$BIN" status --node "$NODE" | jq -r '.sync_info.catching_up')" != "false" ]; then
  echo "the node is still catching up; try again when it is synced" >&2
  exit 1
fi

FILE=$(mktemp)
cat > "$FILE" <<JSON
{
  "pubkey": $("$BIN" comet show-validator --home "$NODE_HOME"),
  "amount": "$AMOUNT",
  "moniker": "$MONIKER",
  "commission-rate": "0.10",
  "commission-max-rate": "0.20",
  "commission-max-change-rate": "0.01",
  "min-self-delegation": "1"
}
JSON
"$BIN" tx staking create-validator "$FILE" --from "$KEY" --chain-id "$CHAIN_ID" \
  --keyring-backend "$KEYRING" --home "$NODE_HOME" --node "$NODE" --fees "$FEES" --gas auto --gas-adjustment 1.5 --yes
rm -f "$FILE"
