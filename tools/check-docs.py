#!/usr/bin/env python3
"""Check local documentation/site links and obvious accidental secrets.

Run from anywhere: python tools/check-docs.py
Only the working tree is inspected; generated files in work/ are ignored.
"""

from __future__ import annotations

import re
import sys
from pathlib import Path
from urllib.parse import unquote, urlsplit


ROOT = Path(__file__).resolve().parent.parent
SKIP_DIRS = {"work", ".git", "node_modules"}
MARKDOWN_LINK = re.compile(r"!?\[[^\]]*\]\(([^)\s]+)(?:\s+\"[^\"]*\")?\)")
HTML_LINK = re.compile(r"(?:href|src)=\"([^\"]+)\"")
SECRET_PATTERNS = {
    "private key block": re.compile(
        r"-----BEGIN (?:RSA |EC |OPENSSH |ENCRYPTED )?PRIVATE KEY-----"
    ),
    "GitHub token": re.compile(r"\b(?:gh[pousr]_[A-Za-z0-9]{30,}|github_pat_[A-Za-z0-9_]{30,})\b"),
    "AWS access key": re.compile(r"\bAKIA[0-9A-Z]{16}\b"),
}


def visible_files():
    for path in ROOT.rglob("*"):
        if not path.is_file():
            continue
        if any(part in SKIP_DIRS for part in path.relative_to(ROOT).parts):
            continue
        yield path


def check_target(source: Path, target: str, is_html: bool) -> tuple[int, list[str]]:
    target = target.strip()
    if target.startswith("<") and target.endswith(">"):
        target = target[1:-1]
    if not target or target.startswith(("#", "/")):
        return 0, []
    if re.match(r"^[a-zA-Z][a-zA-Z0-9+.-]*:", target):
        return 0, []
    if is_html and target.startswith(("mailto:", "data:", "javascript:")):
        return 0, []
    parsed = urlsplit(target)
    if not parsed.path:
        return 0, []
    resolved = (source.parent / unquote(parsed.path)).resolve()
    if not resolved.exists():
        return 1, [
            f"{source.relative_to(ROOT)}: {target} -> {resolved.relative_to(ROOT.resolve()) if resolved.is_relative_to(ROOT.resolve()) else resolved}"
        ]
    return 1, []


def main() -> int:
    markdown = 0
    html = 0
    checked = 0
    broken: list[str] = []
    secret_hits: list[str] = []

    for path in visible_files():
        suffix = path.suffix.lower()
        if suffix not in {".md", ".html", ".htm"}:
            continue
        text = path.read_text(encoding="utf-8", errors="replace")

        for name, pattern in SECRET_PATTERNS.items():
            for match in pattern.finditer(text):
                line = text.count("\n", 0, match.start()) + 1
                secret_hits.append(f"{path.relative_to(ROOT)}:{line}: possible {name}")

        if suffix == ".md":
            markdown += 1
            links = MARKDOWN_LINK.findall(text)
        else:
            html += 1
            links = HTML_LINK.findall(text)
        for target in links:
            count, errors = check_target(path, target, suffix != ".md")
            checked += count
            broken.extend(errors)

    print(
        f"markdown_files={markdown} html_files={html} "
        f"local_links_checked={checked} broken_links={len(broken)} "
        f"secret_hits={len(secret_hits)}"
    )
    for line in broken:
        print(f"BROKEN {line}")
    for line in secret_hits:
        print(f"SECRET {line}")
    return 1 if broken or secret_hits else 0


if __name__ == "__main__":
    sys.exit(main())
