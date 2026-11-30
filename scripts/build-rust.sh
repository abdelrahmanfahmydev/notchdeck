#!/usr/bin/env bash
# Builds the Rust sampler. Run before `swift build`.
set -euo pipefail
root=$(cd "$(dirname "$0")/.." && pwd)
cd "$root/rust"
cargo build --release
test -f target/release/libnotchdeck_metrics.a
echo "built $root/rust/target/release/libnotchdeck_metrics.a"
