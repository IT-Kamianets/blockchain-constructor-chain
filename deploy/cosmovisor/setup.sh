#!/usr/bin/env bash
# Runs the node under Cosmovisor, which swaps the binary at the height of a
# software upgrade and, with auto-download, fetches it from the URL and
# checksum in the upgrade proposal (see scripts/upgrade-info.sh).
#
#   deploy/cosmovisor/setup.sh [/path/to/demod]
#
# Installs Cosmovisor with `go install` if it is missing, then writes
# $NODE_HOME/cosmovisor/genesis/bin/demod and deploy/cosmovisor/cosmovisor.env.
set -euo pipefail

BIN_PATH=${1:-$(command -v demod)}
NODE_HOME=${NODE_HOME:-$HOME/.demo}
NAME=$(basename "$BIN_PATH")

if ! command -v cosmovisor >/dev/null; then
  go install cosmossdk.io/tools/cosmovisor/cmd/cosmovisor@v1.7.3
fi

export DAEMON_NAME=$NAME DAEMON_HOME=$NODE_HOME
cosmovisor init "$BIN_PATH"

ENV_FILE="$(dirname "$0")/cosmovisor.env"
cat > "$ENV_FILE" <<ENV
DAEMON_NAME=$NAME
DAEMON_HOME=$NODE_HOME
# Download the upgrade binary from the proposal, checked against its checksum.
DAEMON_ALLOW_DOWNLOAD_BINARIES=true
# Restart the node on the new binary after the upgrade.
DAEMON_RESTART_AFTER_UPGRADE=true
# Keep a backup of the data before each upgrade (set to true on big nodes to save disk).
UNSAFE_SKIP_BACKUP=false
ENV
echo "wrote $ENV_FILE"
echo "next   sudo cp $ENV_FILE /etc/default/$NAME"
echo "       sudo cp deploy/systemd/$NAME.service /etc/systemd/system/ && sudo systemctl enable --now $NAME"
