#!/usr/bin/env python3
"""Keep the version name in sync across iOS, Android and changelogs.

Build numbers are intentionally not compared: iOS uses the IPA workflow run number and
Android uses the Android workflow run number. Only the marketing version (x.y.z) must
match everywhere.
"""
from __future__ import annotations

import argparse
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent


def read(path: str) -> str:
    return (ROOT / path).read_text(encoding="utf-8")


def project_version() -> str:
    text = read("project.yml")
    m = re.search(r'MARKETING_VERSION:\s*"([^"]+)"', text)
    if not m:
        raise ValueError("MARKETING_VERSION not found in project.yml")
    return m.group(1)


def pubspec_version() -> str:
    text = read("flutter/pubspec.yaml")
    m = re.search(r"^version:\s*([^\s+]+)", text, re.M)
    if not m:
        raise ValueError("version not found in flutter/pubspec.yaml")
    return m.group(1)


def ios_changelog_version() -> str:
    text = read("GlassMusic/AboutSupport.swift")
    start = text.find("VersionLog(")
    if start < 0:
        raise ValueError("VersionLog not found in AboutSupport.swift")
    next_start = text.find("VersionLog(", start + len("VersionLog("))
    block = text[start: next_start if next_start >= 0 else len(text)]
    m = re.search(r'version:\s*"([^"]+)"', block)
    if not m:
        raise ValueError("version not found in the first VersionLog")
    return m.group(1)


def flutter_changelog_version() -> str:
    text = read("flutter/CHANGELOG.md")
    m = re.search(r"^##\s+\[?v?([0-9][0-9A-Za-z.\-]*)\]?", text, re.M)
    if not m:
        raise ValueError("top '## x.y.z' heading not found in flutter/CHANGELOG.md")
    return m.group(1)


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--print-version", action="store_true", help="print the shared version on success")
    args = ap.parse_args()

    try:
        versions = {
            "project.yml (iOS)": project_version(),
            "flutter/pubspec.yaml": pubspec_version(),
            "iOS changelog top": ios_changelog_version(),
            "flutter/CHANGELOG.md top": flutter_changelog_version(),
        }
    except (OSError, ValueError) as exc:
        print(f"version check failed: {exc}", file=sys.stderr)
        return 1

    unique = set(versions.values())
    if len(unique) != 1:
        for name, value in versions.items():
            print(f"{name}: {value}")
        print("\nversion mismatch: all sources must use the same version name", file=sys.stderr)
        return 1

    if args.print_version:
        # CI 通过这个选项取共享版本名；必须只输出一行，不能带校验表格。
        print(next(iter(unique)))
        return 0

    for name, value in versions.items():
        print(f"{name}: {value}")
    print("OK")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
