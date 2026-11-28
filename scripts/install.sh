#!/usr/bin/env bash
# Installs or updates the chain binary from the GitHub releases of this
# repository, after checking it against checksums.txt.
#
#   scripts/install.sh              install the latest release
#   scripts/install.sh v1.2.0       install a given release
#   scripts/install.sh --update     install the latest release if it is newer
#
# Environment:
#   REPO=IT-Kamianets/blockchain-constructor-chain   owner/name on GitHub
#   BINARY=demod                                     the binary
#   PREFIX=~/.local/bin (or /usr/local/bin as root)  where to install
set -euo pipefail

REPO=${REPO:-IT-Kamianets/blockchain-constructor-chain}
BINARY=${BINARY:-demod}
if [ -z "${PREFIX:-}" ]; then
  if [ "$(id -u)" = "0" ]; then PREFIX=/usr/local/bin; else PREFIX=$HOME/.local/bin; fi
fi

UPDATE=false
VERSION=""
case "${1:-}" in
  --update) UPDATE=true ;;
  "") ;;
  *) VERSION=$1 ;;
esac

OS=$(uname -s | tr '[:upper:]' '[:lower:]')
ARCH=$(uname -m)
case "$ARCH" in
  x86_64 | amd64) ARCH=amd64 ;;
  aarch64 | arm64) ARCH=arm64 ;;
  *) echo "unsupported architecture $ARCH" >&2; exit 1 ;;
esac
case "$OS" in
  linux | darwin) ;;
  *) echo "unsupported system $OS; on Windows download the zip from the releases page" >&2; exit 1 ;;
esac

if [ -z "$VERSION" ]; then
  LATEST=$(curl -fsSL "https://api.github.com/repos/$REPO/releases/latest")
  VERSION=$(echo "$LATEST" | grep -m1 '"tag_name"' | cut -d '"' -f4)
  [ -n "$VERSION" ] || { echo "no release found for $REPO" >&2; exit 1; }
fi

if $UPDATE && command -v "$BINARY" >/dev/null; then
  CURRENT=$("$BINARY" version 2>/dev/null | awk '{print $NF}' || true)
  if [ "$CURRENT" = "$VERSION" ]; then
    echo "$BINARY $CURRENT is already the latest release"
    exit 0
  fi
  echo "updating $BINARY $CURRENT to $VERSION"
fi

ARCHIVE="${BINARY}_${VERSION}_${OS}_${ARCH}.tar.gz"
BASE="https://github.com/$REPO/releases/download/$VERSION"
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

curl -fsSL "$BASE/$ARCHIVE" -o "$TMP/$ARCHIVE"
curl -fsSL "$BASE/checksums.txt" -o "$TMP/checksums.txt"
(cd "$TMP" && grep " $ARCHIVE\$" checksums.txt | sha256sum -c - >/dev/null) \
  || { echo "checksum of $ARCHIVE does not match checksums.txt: not installing" >&2; exit 1; }

tar -xzf "$TMP/$ARCHIVE" -C "$TMP"
mkdir -p "$PREFIX"
install -m 0755 "$TMP/${BINARY}_${VERSION}_${OS}_${ARCH}/$BINARY" "$PREFIX/$BINARY"
echo "installed  $PREFIX/$BINARY $VERSION (checksum verified)"
case ":$PATH:" in *":$PREFIX:"*) ;; *) echo "note       add $PREFIX to your PATH" ;; esac
