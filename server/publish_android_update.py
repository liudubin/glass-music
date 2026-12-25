#!/usr/bin/env python3
"""Write android.json for the Glass Music Android in-app updater.

Example:
    python3 publish_android_update.py \
        --dir dist --base-url http://8.163.69.242/glassmusic \
        --version 0.1.11 --build 270 \
        --apk GlassMusicAndroid-v0.1.11-270.apk --notes-file dist/notes.txt

The APK is not parsed: the Android workflow already knows versionName / versionCode
(flutter build --build-name/--build-number) and passes them explicitly.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import sys
from pathlib import Path
from urllib.parse import quote


def sha256_of(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as fp:
        for chunk in iter(lambda: fp.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


def main() -> int:
    ap = argparse.ArgumentParser(description="Publish android.json for Glass Music")
    ap.add_argument("--dir", default=".", help="directory with the APK (also default output dir)")
    ap.add_argument("--base-url", required=True, help="public base URL mapping to --dir")
    ap.add_argument("--version", required=True, help="versionName, e.g. 0.1.11")
    ap.add_argument("--build", required=True, type=int, help="versionCode (Android workflow run number)")
    ap.add_argument("--apk", default="", help="APK file name inside --dir (default: newest *.apk)")
    ap.add_argument("--notes", default="", help="release notes text")
    ap.add_argument("--notes-file", default="", help="file with release notes (overrides --notes)")
    ap.add_argument("--min-sdk", type=int, default=24)
    ap.add_argument("--output", default="", help="output json path (default: <dir>/android.json)")
    args = ap.parse_args()

    directory = Path(args.dir).resolve()
    if args.apk:
        apk = directory / args.apk
    else:
        candidates = sorted(directory.glob("*.apk"), key=lambda p: p.stat().st_mtime)
        if not candidates:
            sys.exit(f"no .apk found in {directory}")
        apk = candidates[-1]
    if not apk.is_file():
        sys.exit(f"apk not found: {apk}")

    notes = args.notes
    if args.notes_file:
        notes = Path(args.notes_file).read_text(encoding="utf-8").strip()

    base = args.base_url.rstrip("/")
    payload = {
        "version": args.version,
        "build": args.build,
        "name": f"GlassMusicv{args.version}",
        "apk_url": f"{base}/{quote(apk.name)}",
        "apk_name": apk.name,
        "sha256": sha256_of(apk),
        "size": apk.stat().st_size,
        "min_sdk": args.min_sdk,
        "notes": notes,
    }
    out = Path(args.output) if args.output else directory / "android.json"
    out.write_text(json.dumps(payload, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f"wrote {out}: version={args.version} build={args.build} apk={apk.name} size={apk.stat().st_size}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
