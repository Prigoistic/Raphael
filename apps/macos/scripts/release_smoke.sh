#!/usr/bin/env bash
# Checks a Raphael.dmg, then runs its app on a CI machine with an empty home folder.
set -euo pipefail

dmg="$1"
version="$2"
fail() { echo "::error::$1" >&2; exit 1; }

tmp="$(mktemp -d)"
mkdir "$tmp/mnt"
pid=""
cleanup() {
  if [ -n "$pid" ]; then kill "$pid" 2>/dev/null || true; wait "$pid" 2>/dev/null || true; fi
  hdiutil detach -quiet "$tmp/mnt" 2>/dev/null || true
  rm -rf "$tmp"
}
trap cleanup EXIT

hdiutil attach -quiet -nobrowse -readonly -mountpoint "$tmp/mnt" "$dmg"
app="$tmp/mnt/Raphael.app"
bin="$app/Contents/MacOS/Raphael"
info() { plutil -extract "$1" raw "$app/Contents/Info.plist"; }

codesign --verify --deep --strict "$app"
[ "$(info CFBundleIdentifier)" = io.github.Prigoistic.Raphael ] || fail "wrong bundle identifier"
[ "$(info CFBundleExecutable)" = Raphael ] || fail "wrong executable name"
[ "$(info CFBundleShortVersionString)" = "$version" ] || fail "the app is not version $version"
if info SUFeedURL >/dev/null 2>&1; then fail "the app has an update feed"; fi
[ -f "$app/Contents/Resources/Licenses/Raphael.txt" ] || fail "the license is missing"
[ -d "$app/Contents/Frameworks/Sparkle.framework" ] || fail "Sparkle is not embedded"

echo "architectures: $(lipo -archs "$bin")"
lipo "$bin" -verify_arch arm64 x86_64 || fail "not a universal app"
foreign="$(otool -L "$bin" | grep '^[[:space:]]' | grep -vE '^[[:space:]]+(/usr/lib/|/System/Library/|@rpath/Sparkle\.framework/)' || true)"
[ -z "$foreign" ] || fail "links libraries outside the system and the bundle: $foreign"

# No build-machine paths, and nothing that names who built it.
find "$app" -type f | while IFS= read -r file; do
  strings -a "$file" | grep -E "/Users/[A-Za-z0-9]|/private/var/folders/|/var/folders/[a-z0-9]|$(id -un)@" | sed "s|^|${file#"$tmp/mnt/"}: |" || true
done | sort -u > "$tmp/paths"
if [ -s "$tmp/paths" ]; then head -40 "$tmp/paths"; fail "local paths in the app"; fi

# The app reads the user's agent histories, so it only ever runs on a CI machine.
if [ "${GITHUB_ACTIONS:-}" != true ]; then echo "static checks ok; launch skipped outside CI"; exit 0; fi

run() {
  local arch="$1" home="$tmp/home-$1"
  mkdir "$home"
  HOME="$home" CFFIXED_USER_HOME="$home" arch "-$arch" "$bin" > "$tmp/$arch.log" 2>&1 &
  pid=$!
  : > "$tmp/$arch.net"
  for _ in $(seq 1 30); do
    sleep 1
    kill -0 "$pid" 2>/dev/null || { cat "$tmp/$arch.log"; fail "$arch: the app exited by itself"; }
    lsof -nP -a -p "$pid" -i >> "$tmp/$arch.net" 2>/dev/null || true
  done
  kill "$pid"; wait "$pid" 2>/dev/null || true; pid=""
  if [ -s "$tmp/$arch.net" ]; then sort -u "$tmp/$arch.net"; fail "$arch: the app opened a network connection by itself"; fi
  [ -d "$home/Library/Application Support/Raphael" ] || fail "$arch: the app did not use the empty home folder"
  echo "$arch: ran for 30 seconds, no network connection"
  find "$home/Library/Application Support" -type f | sed "s|$home/||"
}
run arm64
if arch -x86_64 /usr/bin/true 2>/dev/null; then run x86_64; else echo "x86_64: built but not run, this machine has no Rosetta"; fi
