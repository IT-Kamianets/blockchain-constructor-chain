#!/usr/bin/env bash
# Turns this template into your chain: Go module path, binary, app name,
# chain.yaml and every reference in the scripts, the kit and the website.
# Run it once, right after cloning, on a clean working tree.
#
#   scripts/rename.sh <module-path> <name> <prefix> <coin-display> <coin-symbol> "<coin name>" "<chain name>"
#   scripts/rename.sh github.com/acme/wcoin wcoin wcoin wcoin WCOIN "W Coin" "W Chain"
#
# name    lower case letters and digits; the binary becomes <name>d, the home ~/.<name>
# prefix  the address prefix (wcoin1...); it cannot change after launch
set -euo pipefail
cd "$(dirname "$0")/.."

[ $# -eq 7 ] || { sed -n '2,12p' "$0" >&2; exit 2; }
MODULE=$1 NAME=$2 PREFIX=$3 DISPLAY=$4 SYMBOL=$5 COIN_NAME=$6 CHAIN_NAME=$7

[[ "$NAME" =~ ^[a-z][a-z0-9]{1,30}$ ]] || { echo "name must be lower case letters and digits" >&2; exit 2; }
[[ "$PREFIX" =~ ^[a-z][a-z0-9]{1,15}$ ]] || { echo "prefix must be 2 to 16 lower case letters or digits" >&2; exit 2; }
[[ "$(basename "$MODULE")" == "$NAME" ]] || { echo "the last element of the module path must be the name ($NAME), as Ignite expects" >&2; exit 2; }
if [ -n "$(git status --porcelain 2>/dev/null)" ]; then
  echo "commit or stash your changes first: the rename touches many files" >&2
  exit 2
fi

OLD_MODULE=$(head -1 go.mod | awk '{print $2}')
OLD_NAME=$(grep -m1 '^APPNAME :=' Makefile | awk '{print $3}')
OLD_PREFIX=$(grep -m1 -E '^\s+prefix:' chain.yaml | awk '{print $2}')
OLD_DISPLAY=$(grep -m1 -E '^\s+display:' chain.yaml | awk '{print $2}')
OLD_REPO=IT-Kamianets/blockchain-constructor-chain
NEW_REPO=$(echo "$MODULE" | sed -E 's#^github.com/##')

files() { git ls-files | grep -vE '^(go\.sum|docs/static/openapi\.json)$'; }

# Go module path and imports
files | xargs grep -l "$OLD_MODULE" 2>/dev/null | xargs -r sed -i "s#$OLD_MODULE#$MODULE#g"
# binary, app name and home folder
[ -d "cmd/${OLD_NAME}d" ] && git mv "cmd/${OLD_NAME}d" "cmd/${NAME}d"
[ -f "deploy/systemd/${OLD_NAME}d.service" ] && git mv "deploy/systemd/${OLD_NAME}d.service" "deploy/systemd/${NAME}d.service"
files | xargs grep -lE "${OLD_NAME}d\b|\.${OLD_NAME}\b" 2>/dev/null | xargs -r sed -i -E "s#\b${OLD_NAME}d\b#${NAME}d#g; s#\.${OLD_NAME}\b#.${NAME}#g"
sed -i "s#^APPNAME := .*#APPNAME := ${NAME}#" Makefile
sed -i "s#Name = \"${OLD_NAME}\"#Name = \"${NAME}\"#" app/app.go
# the native coin denom in scripts and the kit
files | xargs grep -l "u${OLD_DISPLAY}\b" 2>/dev/null | grep -v '^chain.yaml$' | xargs -r sed -i -E "s#(^|[^a-z])u${OLD_DISPLAY}\b#\1u${DISPLAY}#g"
# repository links
files | xargs grep -l "$OLD_REPO" 2>/dev/null | xargs -r sed -i "s#$OLD_REPO#$NEW_REPO#g"

# chain.yaml: identity and coin
sed -i -E "s#^(\s+id: )\S+#\1${NAME}-local-1#; s#^(\s+name: )Demo Chain#\1${CHAIN_NAME}#; s#^(\s+prefix: )\S+#\1${PREFIX}#; s#every address starts with ${OLD_PREFIX}1#every address starts with ${PREFIX}1#" chain.yaml
sed -i -E "s#^(\s+name: )Demo Coin#\1${COIN_NAME}#; s#^(\s+symbol: )\S+#\1${SYMBOL}#; s#^(\s+display: )\S+#\1${DISPLAY}#; s#1 ${OLD_DISPLAY} = 10\^6 u${OLD_DISPLAY}#1 ${DISPLAY} = 10^6 u${DISPLAY}#" chain.yaml
sed -i -E "s#(description: ).*#\1A chain created from the IT Kamianets Sovereign chain constructor.#" chain.yaml

# regenerate everything that comes from chain.yaml, then build
go mod tidy >/dev/null
go tool blockchain-chain validate
go tool blockchain-chain ignite --network local --force >/dev/null
go tool blockchain-chain site -repo "https://${MODULE}" >/dev/null
sed -i "s#^REPO ?= .*#REPO ?= https://${MODULE}#" Makefile
go build ./...

echo
echo "renamed to $NAME ($MODULE): binary ${NAME}d, prefix $PREFIX, coin $SYMBOL (u$DISPLAY)"
echo "next       review git diff, commit, then: make serve"
