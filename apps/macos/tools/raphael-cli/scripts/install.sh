#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
. scripts/env.sh
swift build -c release
bin="${RAPHAEL_BIN_DIR:-$HOME/.local/bin}"
mkdir -p "$bin"
rm -f "$bin/raphael"
cp .build/release/raphael "$bin/raphael"
echo "Installed $bin/raphael"
"$bin/raphael" install "$@"
