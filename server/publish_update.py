#!/usr/bin/env python3
"""Scan GlassMusic IPA files and write update.json for the in-app updater.

Example:
    python3 publish_update.py --dir /var/www/glassmusic \
        --base-url http://<your-server-ip>/glassmusic

The app's 设置 → 关于与支持 → 更新服务器 should point at:
    <base-url>/update.json
"""
import argparse
import json
import plistlib
import sys
import zipfile
from pathlib import Path
from urllib.parse import quote

IPA_GLOB = "GlassMusic-*-unsigned.ipa"


def read_ipa_info(path: Path):
    with zipfile.ZipFile(path) as z:
        raw = z.read("Payload/GlassMusic.app/Info.plist")
    plist = plistlib.loads(raw)
    version = str(plist.get("CFBundleShortVersionString") or "").strip()
    build = int(plist.get("CFBundleVersion") or 0)
    return version, build


def version_tuple(version: str):
    parts = []
    for item in version.split("."):
        try:
            parts.append(int(item))
        except ValueError:
            parts.append(0)
    return tuple(parts)


def main():
    ap = argparse.ArgumentParser(description="Publish update.json for Glass Music")
    ap.add_argument("--dir", default=".", help="directory containing IPA files (also default output dir)")
    ap.add_argument("--base-url", required=True, help="public base URL mapping to --dir, e.g. https://example.com/glassmusic")
    ap.add_argument("--notes", default="", help="release notes text")
    ap.add_argument("--notes-file", default="", help="file with release notes (overrides --notes)")
    ap.add_argument("--output", default="", help="output path (default: <dir>/update.json)")
    args = ap.parse_args()

    directory = Path(args.dir).resolve()
    # 包名已改为「Glass Music x.x.x.ipa」，旧的 GlassMusic-*-unsigned.ipa 也一并纳入候选
    files = list(directory.glob(IPA_GLOB)) + list(directory.glob("*.ipa"))
    files = sorted(set(files))
    candidates = []
    for ipa in sorted(files):
        try:
            version, build = read_ipa_info(ipa)
        except Exception as exc:  # noqa: BLE001
            print(f"skip {ipa.name}: {exc}", file=sys.stderr)
            continue
        if not version:
            continue
        candidates.append((ipa.stat().st_mtime, version_tuple(version), build, version, ipa))

    if not candidates:
        sys.exit(f"no valid GlassMusic IPA found in {directory}")

    # 选最近上传的 IPA（按文件修改时间）：版本号会被重置（例如 2.1.x → 0.1.0），
    # 按版本号取最大会永远选中服务器上遗留的旧版本；同一次部署刚 scp 上来的文件 mtime 最新。
    candidates.sort(key=lambda item: (item[0], item[1], item[2]))
    for mtime, _vt, _build, _version, _ipa in candidates:
        print(f"candidate {_ipa.name}: version={_version} build={_build} mtime={int(mtime)}")
    _, _, build, version, ipa = candidates[-1]

    notes = args.notes
    if args.notes_file:
        notes = Path(args.notes_file).read_text(encoding="utf-8").strip()

    base = args.base_url.rstrip("/")
    payload = {
        "version": version,
        "build": build,
        "name": f"Glass Music v{version}",
        "ipa_url": f"{base}/{quote(ipa.name)}",
        "ipa_name": ipa.name,
        "notes": notes,
    }
    out = Path(args.output) if args.output else directory / "update.json"
    out.write_text(json.dumps(payload, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f"wrote {out}: version={version} build={build} ipa={ipa.name}")


if __name__ == "__main__":
    main()
