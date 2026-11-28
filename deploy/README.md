# Validator kit

Everything a node operator needs for this chain: scripts to join a network,
become a validator or launch one, Cosmovisor for upgrades, a systemd unit,
Docker and monitoring. Replace `demod` and `udemo` with your chain's binary
and denom if you renamed the chain.

## The machine

A validator of a small network runs well on 4 cores, 16 GB of memory and a
500 GB SSD, with a stable connection and a public IP. Keep the operating system
updated and only the p2p port (26656) open to the internet; RPC, gRPC and REST
stay local or go behind a proxy.

## Install the binary

Download it from the chain's GitHub releases, or build it:

```
curl -fsSL https://raw.githubusercontent.com/<you>/<chain>/master/scripts/install.sh | bash   # checks the checksum
# or
make build && sudo install build/demod /usr/local/bin/
```

## Join a running network

```
SEEDS=<id@host:26656> deploy/scripts/init-node.sh <moniker> <chain-id> <genesis-url> <genesis-sha256>
deploy/cosmovisor/setup.sh
sudo cp deploy/cosmovisor/cosmovisor.env /etc/default/demod
sudo cp deploy/systemd/demod.service /etc/systemd/system/   # edit User and paths first
sudo systemctl daemon-reload && sudo systemctl enable --now demod
demod status | jq .sync_info.catching_up                     # wait for false
```

`init-node.sh` refuses a genesis whose checksum or chain ID does not match, sets
the seeds and peers, turns on Prometheus metrics and sets the minimum gas price
(`MIN_GAS_PRICES`, default `0.025udemo`).

## Become a validator

On a synced node, with an operator key that holds the self-delegation and fees:

```
demod keys add validator --keyring-backend file
deploy/scripts/create-validator.sh <moniker> <chain-id> 1000000udemo
```

## Launch a new network (genesis validators)

1. The coordinator publishes the pre-launch `genesis.json` with the validators'
   accounts funded (from the `testnet` or `mainnet` network of `chain.yaml`).
2. Each validator runs `deploy/scripts/gentx.sh <moniker> <chain-id> <amount>` and
   sends back the gentx file.
3. The coordinator runs `demod genesis collect-gentxs` and `demod genesis validate`,
   then publishes the final genesis and its sha256.
4. Everyone runs `init-node.sh` with that genesis and starts at the agreed time.

`scripts/localnet.sh start 3` rehearses exactly this on one machine.

## Upgrades

Upgrades come through governance proposals that name the release and its
binaries. With `DAEMON_ALLOW_DOWNLOAD_BINARIES=true` Cosmovisor downloads the
binary from the proposal, checks its checksum and switches at the upgrade height.
`scripts/upgrade-info.sh <version>` writes that part of the proposal from the
GitHub release. Without auto-download, put the new binary in
`$DAEMON_HOME/cosmovisor/upgrades/<name>/bin/` before the height.

## Docker

```
NODE_HOME=deploy/docker/data/node deploy/scripts/init-node.sh <moniker> <chain-id> <genesis>
docker compose -f deploy/docker/compose.yml up -d
```

The compose file runs the node with Prometheus (`127.0.0.1:9091`) and Grafana
(`127.0.0.1:3000`). Add the CometBFT dashboard from the Grafana library and point
it at Prometheus.

## Keys

- The consensus key (`config/priv_validator_key.json`) signs blocks. Run it in one
  place only: two nodes signing with it means double signing and slashing. On a
  public network prefer a remote signer such as Horcrux or TMKMS.
- The operator key controls the stake. Keep its mnemonic offline; use the `file`
  keyring on servers, never `test`.
- Never put a mnemonic or a key into a repository, a CI log or an image.

## Monitoring

Watch block height, missed blocks (`demod query slashing signing-info $(demod comet show-validator)`),
peers, disk and memory. CometBFT metrics are on `:26660`
(`deploy/monitoring/prometheus.yml`).
