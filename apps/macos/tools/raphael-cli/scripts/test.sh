#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
. scripts/env.sh
dev="$(xcode-select -p)"
plugins="$dev/usr/lib/swift/host/plugins/testing"
if [ -d "$plugins" ]; then
  exec swift test -Xswiftc -plugin-path -Xswiftc "$plugins"
fi
exec swift test
