#!/usr/bin/env python3
"""Replace visible upstream Fedora product names with Zarya OS.

The installer is built from Fedora's Anaconda WebUI.  Most of its product
name comes from /etc/os-release, but a few messages are hard-coded in the
compiled bundle and in the translation catalogues.  This build-time patch
changes only those user-visible strings.  Anaconda is still credited as the
upstream installer ("Powered by Anaconda" in the About dialog).

Run inside the installer image, after anaconda-webui has been installed.
"""

from __future__ import annotations

import gzip
import pathlib
import sys

ROOT = pathlib.Path("/usr/share/cockpit/anaconda-webui")

# Exact source strings in the compiled JavaScript.  Keep the replacements in
# the same order as the source text so that longer phrases win first.
JS_REPLACEMENTS = [
    (b"No existing Fedora Linux system found.", b"No existing Zarya OS system found."),
    (b"Welcome to Fedora Linux", b"Welcome to Zarya OS"),
    (b"Fedora linux requires at least $0 of disk space.", b"Zarya OS requires at least $0 of disk space."),
    (b"Reinstall Fedora", b"Reinstall Zarya OS"),
    (b"Reusable Fedora with a Windows system along found.", b"Reusable Zarya OS with a Windows system along found."),
]

# Translation catalogues contain the same messages as keys and translated
# values.  In addition to the exact source strings, replace shorter product
# names inside translated sentences (for example "Добро пожаловать в Fedora
# Linux").  These files contain message text only, not installer logic.
PO_REPLACEMENTS = [
    (b"No existing Fedora Linux system found.", b"No existing Zarya OS system found."),
    (b"Welcome to Fedora Linux", b"Welcome to Zarya OS"),
    (b"Fedora linux requires at least $0 of disk space.", b"Zarya OS requires at least $0 of disk space."),
    (b"Reinstall Fedora", b"Reinstall Zarya OS"),
    (b"Reusable Fedora with a Windows system along found.", b"Reusable Zarya OS with a Windows system along found."),
    (b"Fedora Linux", b"Zarya OS"),
    (b"Fedora linux", b"Zarya OS"),
    (b"Fedora", b"Zarya OS"),
]


def replace_all(data: bytes, replacements: list[tuple[bytes, bytes]]) -> tuple[bytes, int]:
    count = 0
    for old, new in replacements:
        n = data.count(old)
        if n:
            data = data.replace(old, new)
            count += n
    return data, count


def rewrite(path: pathlib.Path, replacements: list[tuple[bytes, bytes]]) -> int:
    compressed = path.suffix == ".gz"
    raw = path.read_bytes()
    data = gzip.decompress(raw) if compressed else raw
    data, count = replace_all(data, replacements)
    if not count:
        return 0
    out = gzip.compress(data, compresslevel=9, mtime=0) if compressed else data
    path.write_bytes(out)
    return count


def main() -> int:
    if not ROOT.is_dir():
        print(f"anaconda-webui directory not found: {ROOT}", file=sys.stderr)
        return 1

    total = 0
    files = 0

    # Compiled WebUI bundle (pre-compressed for the Cockpit web server).
    for name in ("index.js.gz", "index.js"):
        path = ROOT / name
        if path.exists():
            n = rewrite(path, JS_REPLACEMENTS)
            if n:
                total += n
                files += 1

    # Locale catalogues.
    catalogues = sorted(ROOT.glob("po.*.js.gz")) + sorted(ROOT.glob("po.*.js"))
    for path in catalogues:
        if not path.is_file():
            continue
        n = rewrite(path, PO_REPLACEMENTS)
        if n:
            total += n
            files += 1

    print(f"patched {total} Zarya OS branding replacements in {files} WebUI files")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
