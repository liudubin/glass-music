#!/usr/bin/env python3
"""Bracket balance checker for Swift sources (no Swift toolchain needed).

Strips comments and string-literal contents (interpolations included), then reports
per-file balance of (), [], {} and the line where nesting first goes negative.

Usage: python tools/check_brackets.py GlassMusic Tests
"""
from __future__ import annotations

import sys
from pathlib import Path

OPEN = {"(": ")", "[": "]", "{": "}"}
CLOSE = {v: k for k, v in OPEN.items()}


def strip_swift(src: str) -> str:
    out = []
    i, n = 0, len(src)
    while i < n:
        c = src[i]
        if src.startswith("//", i):
            j = src.find("\n", i)
            i = n if j < 0 else j
            continue
        if src.startswith("/*", i):
            depth = 1
            i += 2
            while i < n and depth:
                if src.startswith("/*", i):
                    depth += 1
                    i += 2
                elif src.startswith("*/", i):
                    depth -= 1
                    i += 2
                else:
                    i += 1
            continue
        if src.startswith('#"', i):  # raw string #"..."#
            j = src.find('"#', i + 2)
            i = n if j < 0 else j + 2
            out.append('""')
            continue
        if c == '"':
            # multi-line """ """
            if src.startswith('"""', i):
                j = src.find('"""', i + 3)
                i = n if j < 0 else j + 3
                out.append('""')
                continue
            i += 1
            depth = 0
            while i < n:
                ch = src[i]
                if ch == "\\" and i + 1 < n:
                    if src[i + 1] == "(":
                        depth += 1
                    i += 2
                    continue
                if ch == "(" and depth == 0:
                    pass
                elif ch == "(":
                    depth += 1
                elif ch == ")" and depth:
                    depth -= 1
                elif ch == '"' and depth == 0:
                    i += 1
                    break
                i += 1
            out.append('""')
            continue
        out.append(c)
        i += 1
    return "".join(out)


def check(path: Path) -> list[str]:
    src = path.read_text(encoding="utf-8")
    code = strip_swift(src)
    stack: list[tuple[str, int]] = []
    line = 1
    problems = []
    for ch in code:
        if ch == "\n":
            line += 1
        elif ch in OPEN:
            stack.append((ch, line))
        elif ch in CLOSE:
            if not stack:
                problems.append(f"{path}:{line}: unmatched {ch}")
                continue
            o, ol = stack.pop()
            if OPEN[o] != ch:
                problems.append(f"{path}:{line}: {ch} closes {o} opened at line {ol}")
    for o, ol in stack:
        problems.append(f"{path}: unclosed {o} opened at line {ol}")
    return problems


def main(argv: list[str]) -> int:
    roots = [Path(a) for a in argv[1:]] or [Path(".")]
    files = [p for r in roots for p in ([r] if r.is_file() else r.rglob("*.swift"))]
    bad = 0
    for p in files:
        for msg in check(p):
            print(msg)
            bad += 1
    print(f"checked {len(files)} files, {bad} problems")
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
