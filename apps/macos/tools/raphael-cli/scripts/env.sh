dev="$(xcode-select -p)"
if [ -z "${SDKROOT:-}" ] && [ "$dev" = "/Library/Developer/CommandLineTools" ] && [ ! -e "$dev/usr/lib/swift/host/plugins/libSwiftUIMacros.dylib" ]; then
  sdk="$(ls -d "$dev"/SDKs/MacOSX26.[0-9]*.sdk 2>/dev/null | sort -V | tail -1)"
  [ -n "$sdk" ] || { echo "Command Line Tools lack SwiftUI macros and no macOS 26 SDK was found: install Xcode or set SDKROOT." >&2; exit 1; }
  export SDKROOT="$sdk"
fi
