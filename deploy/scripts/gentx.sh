#!/usr/bin/env bash
# For a genesis validator: creates the operator key (unless it exists) and the
# genesis transaction that the coordinator collects into the launch genesis.
#
#   deploy/scripts/gentx.sh <moniker> <chain-id> <self-delegation, e.g. 1000000udemo>
#
# The coordinator first sends you the pre-launch genesis.json with your account
# funded; put it into $NODE_HOME/config/genesis.json, then run this script and
# send back the file it prints. Keep the key and node_key.json/priv_validator_key.json safe.
#
# Environment: BIN=demod, NODE_HOME=~/.demo, KEY=validator, KEYRING=file
set -euo pipefail

MONIKER=${1:?moniker}
CHAIN_ID=${2:?chain id}
AMOUNT=${3:?self-delegation}
BIN=${BIN:-demod}
NODE_HOME=${NODE_HOME:-$HOME/.demo}
KEY=${KEY:-validator}
KEYRING=${KEYRING:-file}

[ -f "$NODE_HOME/config/genesis.json" ] || "$BIN" init "$MONIKER" --chain-id "$CHAIN_ID" --home "$NODE_HOME" >/dev/null 2>&1

if ! "$BIN" keys show "$KEY" --keyring-backend "$KEYRING" --home "$NODE_HOME" >/dev/null 2>&1; then
  echo "creating the operator key $KEY; write down the mnemonic it prints and keep it offline"
  "$BIN" keys add "$KEY" --keyring-backend "$KEYRING" --home "$NODE_HOME"
fi

"$BIN" genesis gentx "$KEY" "$AMOUNT" --chain-id "$CHAIN_ID" --moniker "$MONIKER" \
  --commission-rate 0.10 --commission-max-rate 0.20 --commission-max-change-rate 0.01 \
  --min-self-delegation 1 --keyring-backend "$KEYRING" --home "$NODE_HOME"

echo "send this file to the coordinator:"
ls "$NODE_HOME"/config/gentx/gentx-*.json
