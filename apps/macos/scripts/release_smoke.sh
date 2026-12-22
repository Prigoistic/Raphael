#!/usr/bin/env bash
# Checks a Raphael.dmg, then runs its app on a CI machine with sample files as its home folder.
set -euo pipefail

dmg="$1"
version="$2"
fail() { echo "::error::$1" >&2; exit 1; }

root="$(cd "$(dirname "$0")/.." && pwd)"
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

archs="$(lipo -archs "$bin")"
echo "architectures: $archs"
for arch in arm64 x86_64; do
  [[ " $archs " == *" $arch "* ]] || fail "no $arch code in the app"
done
foreign="$(otool -L "$bin" | grep '^[[:space:]]' | grep -vE '^[[:space:]]+(/usr/lib/|/System/Library/|@rpath/Sparkle\.framework/)' || true)"
[ -z "$foreign" ] || fail "links libraries outside the system and the bundle: $foreign"

while IFS= read -r file; do
  strings -a "$file" | sed "s|^|${file#"$app/"}: |" >> "$tmp/strings"
done < <(find "$app" -type f)
grep -qF 'https://github.com/Prigoistic/Raphael' "$tmp/strings" || fail "could not read the text in the app"
if grep -E '/Users/[A-Za-z0-9]|/var/folders/[a-z0-9]' "$tmp/strings" | sort -u; then fail "paths of the build machine in the app"; fi
if grep -E 'jazzyalex\.github\.io|api\.github\.com|docs\.google\.com' "$tmp/strings" | sort -u; then fail "a service of the upstream author in the app"; fi

# The app reads the user's agent histories, so it only ever runs on a CI machine.
if [ "${GITHUB_ACTIONS:-}" != true ]; then echo "static checks ok; launch skipped outside CI"; exit 0; fi

# The system log has every URLSession and Network connection; lsof misses them.
connections() {
  /usr/bin/log show --last 10m --style compact \
    --predicate "subsystem == 'com.apple.network' AND category == 'connection' AND processID == $1" | tail -n +2
}

run() {
  local arch="$1" home="$tmp/home-$1" support="$tmp/home-$1/Library/Application Support/Raphael"
  local sessions=0 notes=0 app_pid control_pid opened
  mkdir -p "$home/.codex/sessions/2026/08/03" "$home/.codex/memories"
  cp "$root/Resources/Fixtures/stage0/agents/codex/small.jsonl" \
    "$home/.codex/sessions/2026/08/03/rollout-2026-08-03T10-48-56-019fc8be-3658-7ca3-9e29-000000000000.jsonl"
  echo '# A sample memory' > "$home/.codex/memories/sample.md"

  HOME="$home" CFFIXED_USER_HOME="$home" arch "-$arch" "$bin" > "$tmp/$arch.log" 2>&1 &
  pid=$!
  app_pid=$pid
  for second in $(seq 1 90); do
    sleep 1
    kill -0 "$pid" 2>/dev/null || { cat "$tmp/$arch.log"; fail "$arch: the app exited by itself"; }
    [ "$second" -ge 30 ] || continue
    sessions="$(sqlite3 "$support/index.db" 'select count(*) from session_meta' || true)"
    notes="$(sqlite3 "$support/memories.sqlite" 'select count(*) from personal_files' || true)"
    if [ "$sessions" = 1 ] && [ "$notes" = 1 ]; then break; fi
  done
  kill "$pid"; wait "$pid" 2>/dev/null || true; pid=""
  [ "$sessions" = 1 ] || fail "$arch: indexed ${sessions:-no} sessions, expected the sample one"
  [ "$notes" = 1 ] || fail "$arch: indexed ${notes:-no} memory files, expected the sample one"

  # A connection made after the app quit must show up first, or an empty log proves nothing.
  nscurl https://github.com/ > /dev/null 2>&1 &
  control_pid=$!
  wait "$control_pid" || true
  for _ in $(seq 1 30); do
    [ -z "$(connections "$control_pid")" ] || break
    sleep 1
  done
  [ -n "$(connections "$control_pid")" ] || fail "the system log does not show connections on this machine"
  opened="$(connections "$app_pid")"
  if [ -n "$opened" ]; then head -20 <<< "$opened"; fail "$arch: the app opened a network connection by itself"; fi

  echo "$arch: ran for $second seconds, indexed the sample session and memory, opened no connection"
  echo "$arch: files it wrote:"
  find "$home" -type f -not -path '*/.codex/*' -not -name .archive-mutation.lock | sed "s|$home/|  |"
}
run arm64
if arch -x86_64 /usr/bin/true 2>/dev/null; then run x86_64; else echo "x86_64: built but not run, this machine has no Rosetta"; fi
