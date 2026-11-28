#!/usr/bin/env bash
# Prepares a node to join a network of this chain.
#
#   deploy/scripts/init-node.sh <moniker> <chain-id> <genesis-url-or-file> [genesis-sha256]
#
# Environment (optional):
#   BIN=demod            the chain binary
#   NODE_HOME=~/.demo    the node home
#   SEEDS=id@host:26656,...            seed nodes
#   PEERS=id@host:26656,...            persistent peers
#   MIN_GAS_PRICES=0.025udemo          fees the node accepts
set -euo pipefail

MONIKER=${1:?moniker}
CHAIN_ID=${2:?chain id}
GENESIS=${3:?genesis url or file}
GENESIS_SHA256=${4:-}
BIN=${BIN:-demod}
NODE_HOME=${NODE_HOME:-$HOME/.demo}
MIN_GAS_PRICES=${MIN_GAS_PRICES:-0.025udemo}

if [ -e "$NODE_HOME/config/genesis.json" ]; then
  echo "$NODE_HOME already holds a node; move it away first" >&2
  exit 1
fi

"$BIN" init "$MONIKER" --chain-id "$CHAIN_ID" --home "$NODE_HOME" >/dev/null 2>&1

if [ -f "$GENESIS" ]; then
  cp "$GENESIS" "$NODE_HOME/config/genesis.json"
else
  curl -fsSL "$GENESIS" -o "$NODE_HOME/config/genesis.json"
fi
if [ -n "$GENESIS_SHA256" ]; then
  echo "$GENESIS_SHA256  $NODE_HOME/config/genesis.json" | sha256sum -c - >/dev/null \
    || { echo "genesis checksum does not match: refusing to continue" >&2; exit 1; }
fi
[ "$(jq -r .chain_id "$NODE_HOME/config/genesis.json")" = "$CHAIN_ID" ] \
  || { echo "the genesis is for $(jq -r .chain_id "$NODE_HOME/config/genesis.json"), not $CHAIN_ID" >&2; exit 1; }

CONFIG="$NODE_HOME/config/config.toml"
APP="$NODE_HOME/config/app.toml"
sed -i "s|^seeds = .*|seeds = \"${SEEDS:-}\"|" "$CONFIG"
sed -i "s|^persistent_peers = .*|persistent_peers = \"${PEERS:-}\"|" "$CONFIG"
sed -i 's|^prometheus = false|prometheus = true|' "$CONFIG"
sed -i "s|^minimum-gas-prices = .*|minimum-gas-prices = \"$MIN_GAS_PRICES\"|" "$APP"

echo "node ready in $NODE_HOME"
echo "node id    $("$BIN" comet show-node-id --home "$NODE_HOME")"
echo "next       $BIN start --home $NODE_HOME   (or deploy/cosmovisor/setup.sh)"
