#!/usr/bin/env python3
"""Split a large Zarya OS release asset for GitHub Releases and join it back.

GitHub limits each release asset to less than 2 GiB.  The tool writes numbered
parts, SHA256SUMS and a small release manifest; ``join`` verifies every part
and the final file before publishing it locally.
"""

from __future__ import annotations

import argparse
import hashlib
import json
import sys
from datetime import datetime, timezone
from pathlib import Path


DEFAULT_CHUNK_SIZE = 1_800_000_000  # decimal 1.8 GB, comfortably below 2 GiB
READ_SIZE = 4 * 1024 * 1024


def sha256_file(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as handle:
        while True:
            block = handle.read(READ_SIZE)
            if not block:
                break
            digest.update(block)
    return digest.hexdigest()


def split(args: argparse.Namespace) -> int:
    source = args.file.resolve()
    if not source.is_file():
        print(f"not a file: {source}", file=sys.stderr)
        return 1
    if args.chunk_size <= 0 or args.chunk_size >= 2 * 1024**3:
        print("--chunk-size must be positive and below 2 GiB", file=sys.stderr)
        return 1

    output = args.output_dir.resolve()
    output.mkdir(parents=True, exist_ok=True)
    part_prefix = source.name
    parts = []
    iso_hash = hashlib.sha256()
    index = 0

    with source.open("rb") as handle:
        total = 0
        while True:
            index += 1
            part_name = f"{part_prefix}.part{index:03d}"
            part_path = output / part_name
            part_hash = hashlib.sha256()
            written = 0
            with part_path.open("wb") as target:
                while written < args.chunk_size:
                    block = handle.read(min(READ_SIZE, args.chunk_size - written))
                    if not block:
                        break
                    target.write(block)
                    part_hash.update(block)
                    iso_hash.update(block)
                    written += len(block)
                    total += len(block)
            if written == 0:
                part_path.unlink()
                index -= 1
                break
            parts.append(
                {
                    "name": part_name,
                    "size": written,
                    "sha256": part_hash.hexdigest(),
                }
            )
            print(f"part {part_name}: {written} bytes")
            if written < args.chunk_size:
                break

    iso_size = source.stat().st_size
    if total != iso_size:
        print("size mismatch after splitting", file=sys.stderr)
        return 1

    manifest = {
        "manifest_version": 1,
        "release_id": args.release_id,
        "product_version": args.release_id,
        "build_id": args.build_id,
        "channel": args.channel,
        "tag": args.tag,
        "source_commit": args.source_commit,
        "created_at": datetime.now(timezone.utc).isoformat(),
        "iso": {
            "name": source.name,
            "size": iso_size,
            "sha256": iso_hash.hexdigest(),
            "parts": parts,
        },
        "verification": {
            "sha256s": "SHA256SUMS",
            "public_key": "zarya-cosign.pub",
            "signature": "SHA256SUMS.sig",
        },
    }

    manifest_path = output / "release-manifest.json"
    manifest_path.write_text(
        json.dumps(manifest, ensure_ascii=False, indent=2) + "\n",
        encoding="utf-8",
    )
    checksums = [f"{part['sha256']}  {part['name']}" for part in parts]
    checksums.append(f"{iso_hash.hexdigest()}  {source.name}")
    (output / "SHA256SUMS").write_text("\n".join(checksums) + "\n", encoding="utf-8")
    print(f"manifest: {manifest_path}")
    print(f"iso sha256: {iso_hash.hexdigest()}")
    print(f"parts: {len(parts)}")
    return 0


def join(args: argparse.Namespace) -> int:
    manifest_path = args.manifest.resolve()
    manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
    iso = manifest.get("iso") or {}
    parts = iso.get("parts") or []
    if not parts:
        print("manifest contains no parts", file=sys.stderr)
        return 1

    source_dir = manifest_path.parent
    output_dir = args.output_dir.resolve() if args.output_dir else source_dir
    output_dir.mkdir(parents=True, exist_ok=True)
    target = output_dir / iso["name"]
    temp_target = target.with_name(target.name + ".join.tmp")

    final_hash = hashlib.sha256()
    total = 0
    try:
        with temp_target.open("wb") as out:
            for part in parts:
                part_path = source_dir / part["name"]
                if not part_path.is_file():
                    print(f"missing part: {part_path}", file=sys.stderr)
                    return 1
                if part_path.stat().st_size != part["size"]:
                    print(f"size mismatch: {part['name']}", file=sys.stderr)
                    return 1
                part_hash = hashlib.sha256()
                with part_path.open("rb") as handle:
                    while True:
                        block = handle.read(READ_SIZE)
                        if not block:
                            break
                        out.write(block)
                        part_hash.update(block)
                        final_hash.update(block)
                        total += len(block)
                if part_hash.hexdigest() != part["sha256"]:
                    print(f"checksum mismatch: {part['name']}", file=sys.stderr)
                    return 1
                print(f"verified {part['name']}")
        if total != iso["size"]:
            print("joined size mismatch", file=sys.stderr)
            return 1
        if final_hash.hexdigest() != iso["sha256"]:
            print("joined checksum mismatch", file=sys.stderr)
            return 1
        temp_target.replace(target)
    finally:
        if temp_target.exists():
            temp_target.unlink()
    print(f"verified and joined: {target}")
    return 0


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    sub = parser.add_subparsers(dest="command", required=True)

    split_parser = sub.add_parser("split", help="split a release asset")
    split_parser.add_argument("file", type=Path)
    split_parser.add_argument("--output-dir", type=Path, required=True)
    split_parser.add_argument("--chunk-size", type=int, default=DEFAULT_CHUNK_SIZE)
    split_parser.add_argument("--release-id", required=True)
    split_parser.add_argument("--channel", choices=("stable", "alpha"), required=True)
    split_parser.add_argument("--tag", default="")
    split_parser.add_argument("--build-id", default="")
    split_parser.add_argument("--source-commit", default="")
    split_parser.set_defaults(func=split)

    join_parser = sub.add_parser("join", help="verify parts and join them back")
    join_parser.add_argument("manifest", type=Path)
    join_parser.add_argument("--output-dir", type=Path)
    join_parser.set_defaults(func=join)

    args = parser.parse_args()
    return args.func(args)


if __name__ == "__main__":
    sys.exit(main())
