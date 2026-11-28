#!/usr/bin/env bash
# A local network of several validators, on one machine, built the way a real
# launch is: every validator makes a gentx, a coordinator collects them, and
# all nodes start from the same genesis. For testing consensus, slashing and
# upgrades by hand; Ignite's `ignite cosmos chain serve` runs one validator.
#
#   scripts/localnet.sh start [validators=3]   build, create and start the network
#   scripts/localnet.sh stop                   stop it
#
# Homes go to ./build/localnet/node<N>, ports are 26657 + 10*N (RPC) and so on.
set -euo pipefail
cd "$(dirname "$0")/.."

N=${2:-3}
DIR=build/localnet
CHAIN_ID=localnet-1
DENOM=u$(grep -m1 -E '^\s+display:' chain.yaml | awk '{print $2}')
BIN=build/demod

stop() { pkill -f "$PWD/$DIR/node" 2>/dev/null || true; }

if [ "${1:-}" = "stop" ]; then stop; exit 0; fi
[ "${1:-}" = "start" ] || { echo "usage: $0 start [validators] | stop" >&2; exit 2; }

stop
make build >/dev/null
rm -rf "$DIR"
mkdir -p "$DIR"

home() { echo "$PWD/$DIR/node$1"; }
port() { echo $((26657 + 10 * $1 + $2)); } # node, offset

# 1. every validator: init, key, funded genesis account
for i in $(seq 0 $((N - 1))); do
  H=$(home "$i")
  "$BIN" init "node$i" --chain-id "$CHAIN_ID" --home "$H" >/dev/null 2>&1
  "$BIN" keys add val --keyring-backend test --home "$H" >/dev/null 2>&1
  ADDR=$("$BIN" keys show val -a --keyring-backend test --home "$H")
  "$BIN" genesis add-genesis-account "$ADDR" "1000000000000$DENOM" --home "$(home 0)" >/dev/null
done

# 2. the coordinator (node0) sets the native coin everywhere in genesis
G="$(home 0)/config/genesis.json"
jq --arg d "$DENOM" '
  .app_state.staking.params.bond_denom = $d
  | .app_state.staking.params.key_rotation_fee.denom = $d
  | .app_state.mint.params.mint_denom = $d
  | .app_state.gov.params.min_deposit[0].denom = $d
  | .app_state.gov.params.expedited_min_deposit[0].denom = $d
  | .app_state.gov.params.voting_period = "60s"
  | .app_state.gov.params.expedited_voting_period = "30s"' "$G" > "$G.tmp" && mv "$G.tmp" "$G"

# 3. every validator makes its gentx from the coordinator's genesis
for i in $(seq 0 $((N - 1))); do
  H=$(home "$i")
  [ "$i" -eq 0 ] || cp "$G" "$H/config/genesis.json"
  "$BIN" genesis gentx val "100000000$DENOM" --chain-id "$CHAIN_ID" --keyring-backend test --home "$H" >/dev/null 2>&1
  [ "$i" -eq 0 ] || cp "$H"/config/gentx/*.json "$(home 0)/config/gentx/"
done

# 4. the coordinator collects them and publishes the genesis
"$BIN" genesis collect-gentxs --home "$(home 0)" >/dev/null 2>&1
"$BIN" genesis validate "$G" >/dev/null

# 5. every node: the same genesis, own ports, peers, then start
PEERS=""
for i in $(seq 0 $((N - 1))); do
  PEERS+="$("$BIN" comet show-node-id --home "$(home "$i")")@127.0.0.1:$(port "$i" -1),"
done
for i in $(seq 0 $((N - 1))); do
  H=$(home "$i")
  [ "$i" -eq 0 ] || cp "$G" "$H/config/genesis.json"
  C="$H/config/config.toml"
  sed -i "s|^laddr = \"tcp://127.0.0.1:26657\"|laddr = \"tcp://127.0.0.1:$(port "$i" 0)\"|" "$C"
  sed -i "s|^laddr = \"tcp://0.0.0.0:26656\"|laddr = \"tcp://127.0.0.1:$(port "$i" -1)\"|" "$C"
  sed -i "s|^persistent_peers = .*|persistent_peers = \"${PEERS%,}\"|" "$C"
  sed -i 's|^allow_duplicate_ip = false|allow_duplicate_ip = true|' "$C"
  sed -i 's|^addr_book_strict = true|addr_book_strict = false|' "$C"
  sed -i 's|^pprof_laddr = .*|pprof_laddr = ""|' "$C"
  A="$H/config/app.toml"
  sed -i "s|^minimum-gas-prices = .*|minimum-gas-prices = \"0$DENOM\"|" "$A"
  sed -i "s|localhost:9090|127.0.0.1:$(port "$i" 1)|; s|0.0.0.0:9090|127.0.0.1:$(port "$i" 1)|" "$A"
  sed -i "s|tcp://localhost:1317|tcp://127.0.0.1:$(port "$i" 2)|; s|tcp://0.0.0.0:1317|tcp://127.0.0.1:$(port "$i" 2)|" "$A"
  nohup "$PWD/$BIN" start --home "$H" > "$H/node.log" 2>&1 &
done

echo "localnet $CHAIN_ID: $N validators"
for i in $(seq 0 $((N - 1))); do
  echo "  node$i  rpc http://127.0.0.1:$(port "$i" 0)  home $(home "$i")"
done
echo "stop with: $0 stop"
