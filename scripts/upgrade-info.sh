#!/usr/bin/env bash
# Writes the "info" of a software upgrade proposal for a release: the download
# URL of the binary for every platform with its checksum, the format
# Cosmovisor reads to fetch and verify the new binary at the upgrade height.
#
#   scripts/upgrade-info.sh v1.2.0 > upgrade-info.json
#
# Use it as the info field of MsgSoftwareUpgrade:
#   demod tx upgrade software-upgrade v1.2.0 --upgrade-height <h> \
#     --upgrade-info "$(cat upgrade-info.json)" --title ... --summary ... --deposit ... --from ...
#
# Environment: REPO=IT-Kamianets/blockchain-constructor-chain, BINARY=demod
set -euo pipefail

VERSION=${1:?release tag, such as v1.2.0}
REPO=${REPO:-IT-Kamianets/blockchain-constructor-chain}
BINARY=${BINARY:-demod}
BASE="https://github.com/$REPO/releases/download/$VERSION"

SUMS=$(curl -fsSL "$BASE/checksums.txt")
first=true
printf '{\n  "binaries": {\n'
for target in linux/amd64 linux/arm64 darwin/amd64 darwin/arm64; do
  os=${target%/*}
  arch=${target#*/}
  archive="${BINARY}_${VERSION}_${os}_${arch}.tar.gz"
  sum=$(echo "$SUMS" | awk -v f="$archive" '$2 == f {print $1}')
  [ -n "$sum" ] || { echo "no $archive in the checksums of $VERSION" >&2; exit 1; }
  $first || printf ',\n'
  first=false
  printf '    "%s": "%s/%s?checksum=sha256:%s"' "$target" "$BASE" "$archive" "$sum"
done
printf '\n  }\n}\n'
