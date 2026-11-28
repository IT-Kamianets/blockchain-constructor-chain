# Sovereign chain constructor

The starter repository for an independent blockchain with its own native coin,
built with the [IT Kamianets Chain Framework](https://chain.itkamianets.com) on
Cosmos SDK v0.55. One repository holds everything a chain needs:

| Path | What it is |
|---|---|
| `chain.yaml` | What the chain is: chain ID, address prefix, native coin, accounts, module parameters. Everything else is generated from it. |
| `app/` | The Cosmos SDK application, scaffolded by Ignite CLI v30, with the framework modules wired in: [token](https://github.com/IT-Kamianets/blockchain-token), [identity](https://github.com/IT-Kamianets/blockchain-identity) and [rewards](https://github.com/IT-Kamianets/blockchain-rewards). Upgrades in `app/upgrades.go`. |
| `cmd/demod/` | The chain binary: node, CLI and keys. |
| `deploy/` | The validator kit: join a network, become a validator, launch one, Cosmovisor, systemd, Docker, monitoring. |
| `docs/` | The chain's website for GitHub Pages: explorer, endpoints, Add to Keplr, node guide. |
| `scripts/` | `rename.sh`, `smoke-test.sh`, `localnet.sh`, `install.sh`, `upgrade-info.sh`. |
| `.github/workflows/` | CI with a smoke test on a real chain; binaries for every platform on each version tag. |

The template is the neutral `demo` chain: binary `demod`, coin `DEMO` (`udemo`),
addresses `demo1...`.

## Start your chain

You need Go 1.27, [Ignite CLI v30](https://docs.ignite.com), make and jq (on
Windows, use WSL 2 with Ubuntu 24.04).

```
git clone https://github.com/IT-Kamianets/blockchain-constructor-chain wcoin
cd wcoin
git remote set-url origin https://github.com/acme/wcoin.git
scripts/rename.sh github.com/acme/wcoin wcoin wcoin wcoin WCOIN "W Coin" "W Chain"
git add -A && git commit -m "Rename the template to wcoin"
make serve
```

`rename.sh <module-path> <name> <prefix> <coin-display> <coin-symbol> "<coin name>" "<chain name>"`
changes the Go module path, the binary (`wcoind`), the home folder (`~/.wcoin`),
`chain.yaml` and every reference in the scripts, the kit and the website, then
regenerates the files that come from `chain.yaml` and builds. The last element of
the module path must be the name.

Decide the prefix and the coin before a public launch: they cannot change after it.

## Every day

```
make spec          # validate chain.yaml, write config.yml and app/chainspec
make serve         # one local validator with Ignite; rebuilds on changes
make build         # build/demod
make test          # go vet, govulncheck and the unit tests
make smoke-test    # start the chain and check every framework module with real transactions
make site          # docs/chain.json from chain.yaml
scripts/localnet.sh start 3   # a local network of three validators, launched like a real one
```

`chain.yaml` is the source of truth. Edit it, not `config.yml` or
`app/chainspec/chainspec.go`, which `make spec` writes (`go tool blockchain-chain`
is part of this repository's Go tools). CI fails when they are out of date.

## Modules

The framework modules are in `app/app_config.go`:

- **token**: accounts create tokens (`factory/<creator>/<name>`), mint, burn,
  cap the supply, hand over or renounce control. `demod tx token --help`
- **identity**: roles that governance defines and role admins grant, such as an
  issuer role that limits who may create tokens (token's `creator_role` parameter).
- **rewards**: reward programs paid out on a schedule by weight.

A module you do not need comes out of `app/app_config.go` (its imports, module
account, genesis and end block order and its entry in `Modules`) before launch.
After launch, adding or removing a module is a software upgrade.

Your own module, with Ignite:

```
ignite cosmos scaffold module loyalty --dep bank
ignite cosmos scaffold message redeem amount:coin --module loyalty
```

Use the protobuf package `<chain>.<module>.v1`. When a second chain needs the
module, it moves into the framework as `blockchain-<name>`.

## Releases and upgrades

1. Add the upgrade to `app/upgrades.go` with its migrations; rehearse it with
   [blockchain-testing](https://github.com/IT-Kamianets/blockchain-testing)
   (`chaintest.RehearseUpgrade`).
2. Tag the release: `git tag v1.1.0 && git push origin v1.1.0`. The release workflow
   builds the binary for Linux, macOS and Windows and publishes it with `checksums.txt`.
3. `scripts/upgrade-info.sh v1.1.0` writes the binaries map for the proposal;
   validators running Cosmovisor download and verify the binary at the upgrade height.
4. Submit the software upgrade proposal through governance.

Nodes that are not validators update with `scripts/install.sh --update`.

## The website

`docs/` is a static site: chain status, blocks, transactions, accounts, validators,
tokens and a Connect page. Turn on GitHub Pages for the `docs/` folder of the
default branch, and point it at the public endpoints:

```
make site RPC=https://rpc.wcoin.example REST=https://api.wcoin.example
```

The node must allow the site's origin: `cors_allowed_origins` in `config.toml` and
`enabled-unsafe-cors` in `app.toml`, or a proxy that adds the CORS headers.

## Validators

See [deploy/README.md](deploy/README.md).

## Before a mainnet

- A security review of the chain's own modules and the framework modules it uses.
- A public testnet that ran at least one software upgrade.
- A `SECURITY.md` with how to report a vulnerability.

## Built on

[Cosmos SDK](https://docs.cosmos.network) v0.55, CometBFT v0.40, ibc-go v11,
[Ignite CLI](https://docs.ignite.com) v30, and the framework packages
blockchain-core, blockchain-chain, blockchain-token, blockchain-identity,
blockchain-rewards and blockchain-testing. A chain built from this template is an
ordinary Cosmos SDK application: their documentation applies.

## License

MIT
