#!/usr/bin/env bash
# Builds NotchDeck.app: Rust static library, Swift package, then the bundle.
set -euo pipefail
root=$(cd "$(dirname "$0")/.." && pwd)
app="${1:-$root/build/NotchDeck.app}"
cd "$root"
bash scripts/build-rust.sh
swift build -c release --product NotchDeck
binary="$(swift build -c release --show-bin-path)/NotchDeck"
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$binary" "$app/Contents/MacOS/NotchDeck"
cp Support/Info.plist "$app/Contents/Info.plist"
codesign --force --sign - "$app" >/dev/null 2>&1 || echo "ad-hoc signing skipped"
echo "$app"
