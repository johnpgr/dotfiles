#!/usr/bin/python3
"""Publish each clauth Claude profile's usage as an Agent Usage quota file.

Agent Usage (herdr-powertools) reads per-account limits only from the Claude Code
statusline cache (the active login) or from JSON files in
~/.local/state/herdr-usage/quotas. clauth keeps one usage cache per Claude
profile under ~/.clauth/profiles/<name>/usage_cache.json; this script mirrors the
current readings into that directory so every clauth account shows up as its own
source ("Claude · Clauth · <profile>").
"""

import json
import os
import re
import sys
import time
from datetime import datetime, timezone
from pathlib import Path

try:
    import tomllib
except ImportError:  # Python < 3.11
    sys.exit(0)

HOME = Path.home()
CLAUTH = HOME / ".clauth"
OUT_DIR = HOME / ".local" / "state" / "herdr-usage" / "quotas"
PREFIX = "clauth-claude-"
SLUG = re.compile(r"^[a-z0-9][a-z0-9-]{0,23}$")
WEEK_MS = 168 * 60 * 60 * 1000
FIVE_HOUR_MS = 300 * 60 * 1000
SLACK_MS = 5 * 60 * 1000


def parse_iso_ms(value):
    if not isinstance(value, str):
        return None
    try:
        dt = datetime.fromisoformat(value.replace("Z", "+00:00"))
    except ValueError:
        return None
    if dt.tzinfo is None:
        dt = dt.replace(tzinfo=timezone.utc)
    return int(dt.timestamp() * 1000)


def window(entry, at, now, span_ms):
    if not isinstance(entry, dict):
        return None
    pct = entry.get("utilization")
    resets = parse_iso_ms(entry.get("resets_at"))
    if not isinstance(pct, (int, float)) or isinstance(pct, bool):
        return None
    if not 0 <= pct <= 100 or resets is None:
        return None
    if not (at < resets <= at + span_ms + SLACK_MS):
        return None
    if resets <= now:
        return None
    return {"pct": pct, "resets": resets}


def reading(name, now):
    profile = CLAUTH / "profiles" / name
    try:
        config = tomllib.loads((profile / "config.toml").read_text())
    except (OSError, tomllib.TOMLDecodeError):
        config = {}
    if config.get("disabled") is True or config.get("harness") == "codex":
        return None
    cache_path = profile / "usage_cache.json"
    try:
        cache = json.loads(cache_path.read_text())
    except (OSError, ValueError):
        return None
    if not isinstance(cache, dict):
        return None
    fetched = cache.get("fetched_at")
    if not isinstance(fetched, int) or isinstance(fetched, bool) or fetched < 10**12:
        fetched = int(cache_path.stat().st_mtime * 1000)
    at = min(fetched, now)
    entry = {"v": 1, "provider": "claude", "source": "clauth", "account": name, "at": at}
    week = window(cache.get("seven_day"), at, now, WEEK_MS)
    five = window(cache.get("five_hour"), at, now, FIVE_HOUR_MS)
    if week:
        entry["week"] = week
    if five:
        entry["fiveHour"] = five
    if "week" not in entry and "fiveHour" not in entry:
        return None
    return entry


def write_atomic(path, entry):
    text = json.dumps(entry, separators=(",", ":"))
    tmp = path.with_name(f".{path.name}.tmp-{os.getpid()}")
    fd = os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
    try:
        os.write(fd, text.encode())
    finally:
        os.close(fd)
    os.replace(tmp, path)


def main():
    try:
        profiles = tomllib.loads((CLAUTH / "profiles.toml").read_text()).get("profiles", [])
    except (OSError, tomllib.TOMLDecodeError):
        return 0
    now = int(time.time() * 1000)
    OUT_DIR.mkdir(parents=True, exist_ok=True, mode=0o700)
    written = set()
    for name in profiles:
        if not isinstance(name, str) or not SLUG.match(name):
            continue
        entry = reading(name, now)
        if entry is None:
            continue
        filename = f"{PREFIX}{name}.json"
        write_atomic(OUT_DIR / filename, entry)
        written.add(filename)
    for path in OUT_DIR.glob(PREFIX + "*.json"):
        if path.name not in written and path.is_file():
            try:
                path.unlink()
            except OSError:
                pass
    return 0


if __name__ == "__main__":
    sys.exit(main())
