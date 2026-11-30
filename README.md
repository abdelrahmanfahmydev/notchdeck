# NotchDeck

A clean, fast, native macOS deck that lives in the notch: now-playing controls and
live system telemetry, one hover away.

- **Native, not a web view.** AppKit `NSPanel` at the notch, SwiftUI content, no Electron.
- **Fast where it counts.** CPU, memory, disk, network and load are sampled by a Rust
  core through Mach/BSD syscalls and handed to Swift as one small JSON reading.
- **Quiet.** Collapsed it is a 30 pt pill under the notch. Hover or click to expand into
  the deck; Escape or a click elsewhere puts it back.
- **Remembers itself.** Tab, expansion, sampling interval and collapse delay are written
  to `~/Library/Application Support/NotchDeck/state.json` continuously (debounced, atomic).
- **Tested at three levels.** Rust unit tests, Swift unit tests, and a real UI test that
  drives the running app on a macOS GitHub runner through
  [`ui-test-actions`](https://github.com/ui-test-actions/ui-test-actions).

## What it shows

| Tab | Contents |
| --- | --- |
| System | CPU busy/user/system with a 60-sample sparkline, memory used of total, root disk used and free, network down/up rates, plus host, core count, uptime and 1-minute load |
| Now Playing | Artwork, title, artist, progress, previous / play-pause / next, and which backend answered |

## Requirements

- macOS 12 Monterey or newer (Apple silicon or Intel). The notch geometry comes from
  `NSScreen.safeAreaInsets` and `auxiliaryTopLeftArea`/`auxiliaryTopRightArea`, which are
  available from macOS 12; on a Mac or display without a notch the deck falls back to a
  centred pill in the menu bar, so it still works on external monitors.
- To build: Xcode command line tools with Swift 5.9+ and a Rust toolchain (`cargo`).

## Build and run

```bash
bash scripts/build-app.sh          # Rust static lib + swift build + NotchDeck.app
open build/NotchDeck.app
```

The app is an accessory (`LSUIElement`), so it has no Dock icon and no menu bar item; it
lives at the notch.

## Test

```bash
cargo test --manifest-path rust/Cargo.toml   # sampler + rate maths
swift test                                   # state store, formatters, model, sparkline
```

The UI test (`.github/workflows/ui-tests.yml`) runs the built app on a `macos-15` runner
inside a live `ui-test-actions` session. It checks that the deck renders, that the CPU,
memory, disk and network values are populated, switches to Now Playing, verifies the
track title, presses play/pause, closes the deck, and finally asserts that the app wrote
the selected tab into `state.json`. Evidence (accessibility snapshots and screenshots)
is uploaded as a workflow artifact.

### Test affordances

| Environment variable | Effect |
| --- | --- |
| `NOTCHDECK_DEMO=1` | Deterministic metrics and a fake track, so assertions are exact |
| `NOTCHDECK_START_EXPANDED=1` | Start expanded instead of collapsed |
| `NOTCHDECK_READY_FILE=<path>` | Touch a file once the panel is on screen (runner readiness gate) |

## Architecture

```
Sources/NotchDeckCore/   pure Swift: metrics model, formatters, ring buffer, sparkline
                         geometry, state store, app model        (unit tested)
Sources/NotchDeck/       AppKit panel, hover/expand controller, services, SwiftUI views
Sources/MediaBridge/     small Objective-C shim over MediaRemote (private framework)
Sources/CMetrics/        module map for the Rust static library
rust/                    the sampler: Mach/BSD syscalls, rate maths, JSON contract
```

The Rust side exposes three C functions: `nd_init`, `nd_sample_json` and `nd_free`. One
call does every syscall and returns a single JSON object; Swift decodes it into
`MetricsSnapshot`. Keeping the boundary at JSON means the two languages share one
documented contract (`rust/src/model.rs` is the source of truth) instead of a
hand-maintained struct layout.

Media control uses `MediaRemote` through `dlopen`, which is a private framework: it works
today but is not guaranteed by Apple and it is why this app is distributed as source and
built locally rather than through the App Store. When MediaRemote reports nothing, the
"Music/Spotify" button falls back to AppleScript for those two apps.

## Roadmap

- Disk read/write throughput per volume (currently space used/free)
- Menu bar item as an alternative to the notch pill
- Signed, notarized release builds

## Licence

MIT. See `LICENSE`.
