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
import re
import sys
import zipfile
from pathlib import Path
from urllib.parse import quote

IPA_GLOB = "GlassMusic-*-unsigned.ipa"
BUILD_RE = re.compile(r"^[0-9]+(?:\.[0-9]+)*$")


def parse_build(value):
    """Parse CFBundleVersion into the integer build the app compares.

    Apple allows period-separated integers (e.g. "109.1"); the app uses the
    leading integer component (same convention as Swift UpdateChecker), so
    "109.1" -> 109. Missing / malformed values raise ValueError instead of
    silently becoming 0.
    """
    if isinstance(value, bool):
        raise ValueError(f"malformed CFBundleVersion {value!r}")
    if isinstance(value, int):
        if value < 0:
            raise ValueError(f"malformed CFBundleVersion {value!r}")
        return value
    if not isinstance(value, str) or not value.strip():
        raise ValueError(f"missing or malformed CFBundleVersion {value!r}")
    text = value.strip()
    if not BUILD_RE.fullmatch(text):
        raise ValueError(f"malformed CFBundleVersion {value!r}")
    return int(text.split(".", 1)[0])


def read_ipa_info(path: Path):
    with zipfile.ZipFile(path) as z:
        raw = z.read("Payload/GlassMusic.app/Info.plist")
    plist = plistlib.loads(raw)
    version = str(plist.get("CFBundleShortVersionString") or "").strip()
    if not version:
        raise ValueError("missing CFBundleShortVersionString")
    build = parse_build(plist.get("CFBundleVersion"))
    return version, build


def looks_like_glassmusic(name: str) -> bool:
    return name.startswith("GlassMusic") or name.startswith("Glass Music")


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
    malformed = []
    for ipa in sorted(files):
        try:
            version, build = read_ipa_info(ipa)
        except Exception as exc:  # noqa: BLE001
            print(f"WARN skip {ipa.name}: {exc}", file=sys.stderr)
            malformed.append((ipa.stat().st_mtime, ipa, str(exc)))
            continue
        candidates.append((ipa.stat().st_mtime, version_tuple(version), build, version, ipa))

    if not candidates:
        detail = "; ".join(f"{_ipa.name}: {reason}" for _mtime, _ipa, reason in malformed)
        msg = f"no valid GlassMusic IPA found in {directory}"
        if detail:
            msg += f" (invalid candidates: {detail})"
        sys.exit(msg)

    # 选最近上传的 IPA（按文件修改时间）：版本号会被重置（例如 2.1.x → 0.1.0），
    # 按版本号取最大会永远选中服务器上遗留的旧版本；同一次部署刚 scp 上来的文件 mtime 最新。
    candidates.sort(key=lambda item: (item[0], item[1], item[2]))
    for mtime, _vt, _build, _version, _ipa in candidates:
        print(f"candidate {_ipa.name}: version={_version} build={_build} mtime={int(mtime)}")
    _, _, build, version, ipa = candidates[-1]

    # 如果更新的 IPA 校验失败，宁可失败也不要静默发布旧安装包。
    newer_malformed = [
        (_mtime, _ipa, reason)
        for _mtime, _ipa, reason in malformed
        if _mtime > candidates[-1][0] and looks_like_glassmusic(_ipa.name)
    ]
    if newer_malformed:
        detail = "; ".join(f"{_ipa.name}: {reason}" for _mtime, _ipa, reason in newer_malformed)
        sys.exit(f"refusing to publish older IPA {ipa.name}: newer IPA failed validation: {detail}")

    notes = args.notes
    if args.notes_file:
        notes = Path(args.notes_file).read_text(encoding="utf-8").strip()

    base = args.base_url.rstrip("/")
    payload = {
        "version": version,
        "build": build,
        "name": f"GlassMusicv{version}",
        "ipa_url": f"{base}/{quote(ipa.name)}",
        "ipa_name": ipa.name,
        "notes": notes,
    }
    out = Path(args.output) if args.output else directory / "update.json"
    out.write_text(json.dumps(payload, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f"wrote {out}: version={version} build={build} ipa={ipa.name}")


if __name__ == "__main__":
    main()
