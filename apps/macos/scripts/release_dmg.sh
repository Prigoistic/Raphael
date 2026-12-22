#!/usr/bin/env bash
# Builds Raphael.app with Xcode and packs it into dist/Raphael.dmg.
set -euo pipefail
cd "$(dirname "$0")/.."

derived=.deriveddata-release
app=dist/Raphael.app
rm -rf dist
mkdir dist

# The project allows any Sparkle 2.x; a release uses the pinned versions.
pins=AgentSessions.xcodeproj/project.xcworkspace/xcshareddata/swiftpm
mkdir -p "$pins"
cp scripts/native-local-Package.resolved "$pins/Package.resolved"

xcodebuild -quiet -project AgentSessions.xcodeproj -scheme AgentSessions -configuration Release \
  -destination 'generic/platform=macOS' -derivedDataPath "$derived" \
  -onlyUsePackageVersionsFromResolvedFile ARCHS='arm64 x86_64' ONLY_ACTIVE_ARCH=NO build

# The Xcode target keeps its upstream name; the shipped app and process are Raphael.
ditto "$derived/Build/Products/Release/AgentSessions.app" "$app"
mv "$app/Contents/MacOS/AgentSessions" "$app/Contents/MacOS/Raphael"
plutil -replace CFBundleExecutable -string Raphael "$app/Contents/Info.plist"
# Debug entries hold the build machine's paths.
strip -S "$app/Contents/MacOS/Raphael"

licenses="$app/Contents/Resources/Licenses"
packages="$derived/SourcePackages/checkouts"
mkdir "$licenses"
cp LICENSE "$licenses/Raphael.txt"
cp ../../NOTICE "$licenses/NOTICE.txt"
cp ThirdParty/DSHZstd/LICENSE "$licenses/zstd.txt"
cp "$packages/Sparkle/LICENSE" "$licenses/Sparkle.txt"
cp "$packages/swift-markdown/LICENSE.txt" "$licenses/swift-markdown.txt"
cp "$packages/swift-markdown/NOTICE.txt" "$licenses/swift-markdown-NOTICE.txt"
cp "$packages/swift-cmark/COPYING" "$licenses/swift-cmark.txt"

codesign --force --deep --sign - "$app"
codesign --verify --deep --strict "$app"

stage="$(mktemp -d)"
trap 'rm -rf "$stage"' EXIT
ditto "$app" "$stage/Raphael.app"
ln -s /Applications "$stage/Applications"
hdiutil create -quiet -ov -volname Raphael -srcfolder "$stage" -format UDZO dist/Raphael.dmg
(cd dist && shasum -a 256 Raphael.dmg | tee Raphael.dmg.sha256)
