#!/usr/bin/env bash
# Starts the local chain from chain.yaml and checks every framework module with
# real transactions. Needs Go, Ignite CLI v30 and jq. Used by CI.
#   scripts/smoke-test.sh
set -euo pipefail
cd "$(dirname "$0")/.."

APP=$(grep -m1 '^APPNAME :=' Makefile | awk '{print $3}')
BIN=${APP}d
HOME_DIR="${HOME}/.${APP}"
CHAIN_ID=$(grep -m1 -E '^\s+id:' chain.yaml | awk '{print $2}')
DENOM=u$(grep -m1 -E '^\s+display:' chain.yaml | awk '{print $2}')
fail() { echo "FAIL: $*" >&2; exit 1; }

go tool blockchain-chain validate >/dev/null
go tool blockchain-chain ignite --network local >/dev/null

pkill -f "$BIN start" 2>/dev/null || true
rm -rf "$HOME_DIR"
ignite cosmos chain init --yes >/tmp/smoke-init.log 2>&1 || { tail -30 /tmp/smoke-init.log; fail "chain init"; }
"$BIN" start --home "$HOME_DIR" >/tmp/smoke-node.log 2>&1 &
NODE=$!
trap 'kill $NODE 2>/dev/null || true' EXIT
for _ in $(seq 1 60); do "$BIN" status --home "$HOME_DIR" >/dev/null 2>&1 && break; sleep 1; done
sleep 3

D="$BIN --home $HOME_DIR --keyring-backend test"
RPC=http://127.0.0.1:26657
TX="--chain-id $CHAIN_ID --yes --output json --gas auto --gas-adjustment 1.5 --fees 50000$DENOM"
ALICE=$($D keys show alice -a)
BOB=$($D keys show bob -a)
GOV=$($D query auth module-account gov --output json | jq -r '.account.value.address // .account.base_account.address // .account.address')

tx() { # tx args...: sends once, waits for the block, fails on a non-zero code
  local out hash res
  out=$($D tx "$@" $TX 2>/tmp/smoke-tx.err) || { cat /tmp/smoke-tx.err; fail "tx $*"; }
  hash=$(echo "$out" | jq -r .txhash)
  [ "$(echo "$out" | jq -r .code)" = "0" ] || fail "tx $* rejected: $(echo "$out" | jq -r .raw_log)"
  # The result comes from the CometBFT RPC once the transaction is in a block.
  for _ in $(seq 1 30); do
    res=$(curl -s "$RPC/tx?hash=0x$hash" | jq -c '.result.tx_result // empty')
    [ -n "$res" ] && break
    sleep 1
  done
  [ -n "$res" ] || fail "tx $* was not included in a block"
  [ "$(echo "$res" | jq -r .code)" = "0" ] || fail "tx $* failed: $(echo "$res" | jq -r .log)"
}
must_fail() { # tx args...: the transaction must be rejected
  if $D tx "$@" $TX >/dev/null 2>&1; then
    sleep 6
    fail "tx $* was accepted"
  fi
}

echo "== chain $CHAIN_ID, native coin $DENOM"
[ "$($D query bank denom-metadata $DENOM --output json | jq -r .metadata.display)" = "${DENOM#u}" ] || fail "native coin metadata"
[[ "$ALICE" == "$(grep -m1 -E '^\s+prefix:' chain.yaml | awk '{print $2}')1"* ]] || fail "address prefix"

echo "== token: create, mint, cap"
tx token create-denom points --max-supply 1000 --from alice
DEN="factory/$ALICE/points"
tx token mint "400$DEN" "$BOB" --from alice
[ "$($D query bank balance "$BOB" "$DEN" --output json | jq -r .balance.amount)" = "400" ] || fail "mint"
must_fail token mint "700$DEN" --from alice

echo "== identity: governance role gates token creation"
cat > /tmp/smoke-proposal.json <<JSON
{
  "messages": [
    {"@type": "/itkamianets.identity.v1.MsgSetRole", "authority": "$GOV", "role": {"name": "issuer", "description": "may create tokens", "admin": "$ALICE"}},
    {"@type": "/itkamianets.token.v1.MsgUpdateParams", "authority": "$GOV", "params": {"creation_fee": [], "allowed_creators": [], "creator_role": "issuer"}}
  ],
  "deposit": "100000000$DENOM",
  "title": "Issuer role",
  "summary": "Only issuers create tokens",
  "expedited": true
}
JSON
tx gov submit-proposal /tmp/smoke-proposal.json --from alice
PID=$($D query gov proposals --output json | jq -r '.proposals[-1].id')
tx gov vote "$PID" yes --from alice
for _ in $(seq 1 90); do
  STATUS=$($D query gov proposal "$PID" --output json | jq -r .proposal.status)
  [ "$STATUS" = "PROPOSAL_STATUS_PASSED" ] && break
  [ "$STATUS" = "PROPOSAL_STATUS_FAILED" ] || [ "$STATUS" = "PROPOSAL_STATUS_REJECTED" ] && fail "proposal $STATUS: $($D query gov proposal "$PID" --output json | jq -r .proposal.failed_reason)"
  sleep 2
done
[ "$STATUS" = "PROPOSAL_STATUS_PASSED" ] || fail "proposal did not pass in time ($STATUS)"
must_fail token create-denom gold --from bob
tx identity grant-role issuer "$BOB" --from alice
[ "$($D query identity has-role "$BOB" issuer --output json | jq -r .has_role)" = "true" ] || fail "has-role"
tx token create-denom gold --from bob

echo "== rewards: a program pays out in the end blocker"
NOW=$($BIN status --home "$HOME_DIR" | jq -r '.sync_info.latest_block_time // .SyncInfo.latest_block_time')
START=$(date -u -d "$NOW + 5 seconds" +%Y-%m-%dT%H:%M:%SZ)
END=$(date -u -d "$NOW + 10 minutes" +%Y-%m-%dT%H:%M:%SZ)
tx rewards create-program activity "1000000$DENOM" "100000$DENOM" "$START" "$END" 5s --from alice
PROG=$($D query rewards programs --output json | jq -r '.programs[-1].id')
BEFORE=$($D query bank balance "$BOB" "$DENOM" --output json | jq -r .balance.amount)
tx rewards report-weights "$PROG" "{\"address\":\"$BOB\",\"weight\":\"1\"}" --from alice
for _ in $(seq 1 30); do
  AFTER=$($D query bank balance "$BOB" "$DENOM" --output json | jq -r .balance.amount)
  [ "$AFTER" != "$BEFORE" ] && break
  sleep 1
done
[ "$AFTER" -gt "$BEFORE" ] || fail "no rewards payout"

echo "== genesis export"
kill $NODE; sleep 2
"$BIN" export --home "$HOME_DIR" 2>/dev/null | jq -e '.app_state.token.denoms | length >= 2' >/dev/null || fail "export"

echo "SMOKE TEST PASSED"
