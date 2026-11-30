#!/usr/bin/env python3
"""Unattended UI test for NotchDeck.

Runs inside the workflow next to the live ui-test-actions session: waits for the
connection file, drives the real app through the Python SDK, writes evidence and
closes the session so the job can finish.
"""

from __future__ import annotations

import argparse
import glob
import json
import sys
import time
import traceback
from pathlib import Path


def find_connection(pattern: str, timeout_s: int) -> Path:
    deadline = time.monotonic() + timeout_s
    while time.monotonic() < deadline:
        for hit in sorted(glob.glob(pattern, recursive=True)):
            try:
                data = json.loads(Path(hit).read_text(encoding="utf-8"))
            except (OSError, ValueError):
                continue
            if data.get("session_id"):
                return Path(hit)
        time.sleep(0.5)
    raise SystemExit(f"no live connection file matched {pattern!r} within {timeout_s}s")


def nodes_of(snapshot):
    if not isinstance(snapshot, dict):
        return []
    for key in ("nodes", "elements", "items"):
        value = snapshot.get(key)
        if isinstance(value, list):
            return [node for node in value if isinstance(node, dict)]
    return []


def value_of(snapshot, identifier):
    """Read an element's displayed value by accessibility identifier."""
    for node in nodes_of(snapshot):
        names = {str(node.get(key, "")) for key in ("accessibility_id", "id", "label", "name", "ref")}
        if identifier in names:
            for key in ("value", "text", "label", "name"):
                candidate = node.get(key)
                if isinstance(candidate, str) and candidate and candidate != identifier:
                    return candidate
    return None


def snapshot_text(ui):
    full = ui.inspect(format="full", limit=400)["result"]
    return json.dumps(full), full


def wait_for_text(ui, needle, timeout_ms=15000):
    deadline = time.monotonic() + timeout_ms / 1000
    last = ""
    while time.monotonic() < deadline:
        text, full = snapshot_text(ui)
        last = text
        if needle in text:
            return full
        time.sleep(0.4)
    raise RuntimeError(f"never saw {needle!r}; last snapshot: {last[:600]}")


def click_first(ui, selectors):
    errors = []
    for selector in selectors:
        try:
            ui.click(selector, settle="fast")
            return selector
        except Exception as exc:  # noqa: BLE001 - try the next candidate
            errors.append(f"{selector}: {exc}")
    raise RuntimeError("no selector could be clicked -> " + " | ".join(errors))


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--wait-connection", required=True)
    parser.add_argument("--token-file", required=True)
    parser.add_argument("--evidence", default="evidence")
    parser.add_argument("--wait-seconds", type=int, default=900)
    args = parser.parse_args()

    evidence = Path(args.evidence)
    evidence.mkdir(parents=True, exist_ok=True)
    summary = {"steps": {}, "ok": False}

    connection = find_connection(args.wait_connection, args.wait_seconds)
    summary["connection"] = str(connection)
    sys.path.insert(0, str(Path(__file__).resolve().parent.parent / "vendor" / "ui-test-actions"))
    from ui_sdk import LiveUI  # noqa: E402 - vendored path must come first

    ui = LiveUI.open(connection, args.token_file)
    try:
        info = ui.device_info()["result"]
        summary["device"] = {k: info[k] for k in ("platform", "name", "target") if k in info}
        caps = ui.capabilities()
        summary["steps"]["commands"] = len(caps.get("commands") or caps.get("result", {}).get("commands") or [])

        full = wait_for_text(ui, "NotchDeck")
        (evidence / "system-tab.json").write_text(json.dumps(full, indent=2) + "\n", encoding="utf-8")
        summary["steps"]["deck_visible"] = True
        summary["steps"]["cpu_value"] = value_of(full, "CPUValue")
        summary["steps"]["memory_value"] = value_of(full, "MemoryValue")
        summary["steps"]["disk_value"] = value_of(full, "DiskValue")
        summary["steps"]["network_value"] = value_of(full, "NetworkValue")
        (evidence / "system.png").write_bytes(ui.screenshot())

        summary["steps"]["tab_click"] = click_first(ui, [
            {"accessibility_id": "TabNowPlaying"},
            {"label": "Now Playing"},
            {"name": "Now Playing"},
        ])
        playing = wait_for_text(ui, "Demo Track")
        (evidence / "now-playing.json").write_text(json.dumps(playing, indent=2) + "\n", encoding="utf-8")
        summary["steps"]["track_title"] = value_of(playing, "TrackTitle")
        summary["steps"]["media_source"] = value_of(playing, "MediaSource")
        (evidence / "now-playing.png").write_bytes(ui.screenshot())

        # Seek check (demo player, so this proves the scrubber reacts, not real playback).
        # A click in the middle of the 3:00 demo track should move the clock to 1:30.
        try:
            summary["steps"]["seek_click"] = click_first(ui, [
                {"accessibility_id": "TrackProgress"},
                {"label": "Track position"},
            ])
            wait_for_text(ui, "1:30", timeout_ms=4000)
            summary["steps"]["seek_moved_to_1_30"] = True
            (evidence / "after-seek.png").write_bytes(ui.screenshot())
        except Exception as exc:  # noqa: BLE001 - diagnostic, recorded not fatal
            summary["steps"]["seek_moved_to_1_30"] = False
            summary["steps"]["seek_error"] = str(exc)[:300]

        summary["steps"]["transport_click"] = click_first(ui, [
            {"accessibility_id": "MediaToggle"},
            {"label": "Pause"},
            {"label": "Play"},
        ])
        summary["steps"]["close_click"] = click_first(ui, [
            {"accessibility_id": "DeckClose"},
            {"label": "Close"},
        ])
        collapsed = wait_for_text(ui, "DeckOpen")
        (evidence / "collapsed.json").write_text(json.dumps(collapsed, indent=2) + "\n", encoding="utf-8")
        summary["steps"]["collapsed_again"] = True
        (evidence / "collapsed.png").write_bytes(ui.screenshot())

        summary["ok"] = bool(summary["steps"].get("deck_visible") and summary["steps"].get("collapsed_again"))
    except Exception as exc:  # noqa: BLE001 - evidence first, then fail
        summary["error"] = f"{type(exc).__name__}: {exc}"
        summary["traceback"] = traceback.format_exc()
        try:
            (evidence / "failure.png").write_bytes(ui.screenshot())
        except Exception:  # noqa: BLE001
            pass
    finally:
        (evidence / "summary.json").write_text(json.dumps(summary, indent=2) + "\n", encoding="utf-8")
        print(json.dumps(summary, indent=2))
        try:
            ui.close_session()
        except Exception as exc:  # noqa: BLE001
            print(f"close_session failed: {exc}", file=sys.stderr)
    return 0 if summary["ok"] else 1


if __name__ == "__main__":
    sys.exit(main())
