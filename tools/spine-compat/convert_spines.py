#!/usr/bin/env python3
"""Convert Spine 4.2 binary skeletons for older spine-haxe based runtimes.

The converter only rewrites:
1. The binary version string (default: 4.2.9).
2. Physics timeline groups containing multiple records. Those groups are split
   into repeated one-record outer groups to work around spine-haxe switch/break
   handling in unpatched KathyEngine/Psych Engine builds.

It does not recompress textures or modify the .atlas file.
"""

from __future__ import annotations

import argparse
import json
import re
import shutil
import subprocess
import sys
import tempfile
from dataclasses import dataclass
from pathlib import Path
from typing import Any

TOOL_DIR = Path(__file__).resolve().parent
RANGE_EXPORT = TOOL_DIR / "bin" / "range-export.n"

GENERATED_RE = re.compile(
    r"(?:_(?:\d+\.\d+\.\d+(?:-[^_]+)?|haxecompat|compat))$",
    re.IGNORECASE,
)
VERSION_RE = re.compile(r"^(\d+)\.(\d+)\.(\d+)$")


@dataclass
class ExportInfo:
    version: str
    size: int
    consumed: int
    trailing: int
    timelines: int | None
    ranges: list[dict[str, Any]]


def read_varint(data: bytes | bytearray, pos: int) -> tuple[int, int]:
    result = 0
    shift = 0
    while True:
        if pos >= len(data):
            raise ValueError("unexpected end of data while reading varint")
        byte = data[pos]
        pos += 1
        result |= (byte & 0x7F) << shift
        if not (byte & 0x80):
            return result, pos
        shift += 7


def encode_varint(value: int) -> bytes:
    if value < 0:
        raise ValueError("varint value must be non-negative")
    out = bytearray()
    while value > 0x7F:
        out.append((value & 0x7F) | 0x80)
        value >>= 7
    out.append(value)
    return bytes(out)


def read_version(data: bytes) -> tuple[str, int, int]:
    if len(data) < 9:
        raise ValueError("file is too small to be a Spine binary skeleton")
    encoded_length, pos = read_varint(data, 8)
    content_length = encoded_length - 1  # Spine stores UTF-8 byte count + 1.
    if content_length < 0 or pos + content_length > len(data):
        raise ValueError("invalid version string length")
    version = data[pos:pos + content_length].decode("utf-8")
    return version, pos, pos + content_length


def replace_version(data: bytearray, version: str) -> None:
    _, content_start, content_end = read_version(data)
    version_bytes = version.encode("utf-8")
    if len(version_bytes) + 1 > 127:
        raise ValueError("version string is too long for this simple encoder")

    header = data[:8] + bytes([len(version_bytes) + 1]) + version_bytes
    data[:] = header + data[content_end:]


def split_physics_groups(data: bytearray, ranges: list[dict[str, Any]]) -> int:
    """Split multi-record physics groups in-place using original file offsets."""
    edits: list[tuple[int, int, bytes]] = []
    split_groups = 0
    added_outer_groups = 0

    for section in ranges:
        old_count_pos = int(section["countPos"])
        data_start = int(section["dataStart"])
        old_count, count_value_end = read_varint(data, old_count_pos)
        if count_value_end != data_start:
            raise ValueError("physics count offset mismatch; exporter data is incompatible")

        new_count = old_count
        for group in section.get("groups", []):
            records = group.get("records", [])
            if len(records) <= 1:
                continue

            constraint_pos = int(group["constraintPos"])
            constraint_end = int(group["constraintEnd"])
            constraint_bytes = bytes(data[constraint_pos:constraint_end])

            if data[constraint_end] != len(records):
                raise ValueError("physics sub-count does not match exported records")

            for left, right in zip(records, records[1:]):
                if int(left["end"]) != int(right["start"]):
                    raise ValueError("physics records are not contiguous")

            # Keep the first record in the original group.
            edits.append((constraint_end, constraint_end + 1, b"\x01"))

            # Insert repeated one-record groups before every remaining record.
            insertion = bytearray()
            for _record in records[1:]:
                insertion += constraint_bytes + b"\x01"
            insert_at = int(records[1]["start"])
            edits.append((insert_at, insert_at, bytes(insertion)))

            new_count += len(records) - 1
            split_groups += 1
            added_outer_groups += len(records) - 1

        if new_count != old_count:
            edits.append((old_count_pos, data_start, encode_varint(new_count)))

    # Descending order keeps all earlier offsets valid.
    for start, end, replacement in sorted(edits, key=lambda item: item[0], reverse=True):
        data[start:end] = replacement

    return added_outer_groups


def run_exporter(skel: Path, atlas: Path) -> ExportInfo:
    if not RANGE_EXPORT.exists():
        raise FileNotFoundError(
            f"missing {RANGE_EXPORT}; build it with: "
            "haxe -lib spine-haxe -cp src -main CheckSkel -neko bin/range-export.n"
        )

    with tempfile.TemporaryDirectory(prefix="spine-compat-") as cwd_name:
        cwd = Path(cwd_name)
        proc = subprocess.run(
            ["neko", str(RANGE_EXPORT), str(skel), str(atlas)],
            cwd=cwd,
            text=True,
            stdout=subprocess.PIPE,
            stderr=subprocess.STDOUT,
            check=False,
        )
        output = proc.stdout
        ranges_path = cwd / "physics-ranges.json"

        if proc.returncode != 0 or not ranges_path.exists():
            tail = "\n".join(output.splitlines()[-30:])
            raise RuntimeError(f"parser/exporter failed for {skel.name}:\n{tail}")

        version = re.search(r"^version=(.+)$", output, re.MULTILINE)
        size = re.search(r"^bytes=(\d+) consumed=(\d+) trailing=(-?\d+)$", output, re.MULTILINE)
        timelines = re.search(r"^timelines=(\d+)$", output, re.MULTILINE)
        ranges = json.loads(ranges_path.read_text(encoding="utf-8"))

        if not version or not size:
            raise RuntimeError(f"could not parse exporter output:\n{output}")

        return ExportInfo(
            version=version.group(1),
            size=int(size.group(1)),
            consumed=int(size.group(2)),
            trailing=int(size.group(3)),
            timelines=int(timelines.group(1)) if timelines else None,
            ranges=ranges,
        )


def find_atlas(skel: Path) -> Path | None:
    atlas = skel.with_suffix(".atlas")
    if atlas.exists():
        return atlas
    matches = sorted(skel.parent.glob(skel.stem + "*.atlas"))
    return matches[0] if matches else None


def version_tuple(value: str) -> tuple[int, int, int] | None:
    match = VERSION_RE.match(value)
    return tuple(map(int, match.groups())) if match else None  # type: ignore[return-value]


def output_path_for(skel: Path, input_roots: list[Path], output_dir: Path | None, suffix: str) -> Path:
    filename = f"{skel.stem}_{suffix}.skel"
    if output_dir is None:
        return skel.with_name(filename)

    for root in input_roots:
        if root.is_dir():
            try:
                relative = skel.relative_to(root)
                target = output_dir / relative.parent / filename
                target.parent.mkdir(parents=True, exist_ok=True)
                return target
            except ValueError:
                pass
    output_dir.mkdir(parents=True, exist_ok=True)
    return output_dir / filename


def unique_path(path: Path) -> Path:
    if not path.exists():
        return path
    for index in range(1, 1000):
        candidate = path.with_name(f"{path.stem}_{index}{path.suffix}")
        if not candidate.exists():
            return candidate
    raise FileExistsError(f"too many existing outputs for {path}")


def collect_skel_files(paths: list[Path], recursive: bool) -> tuple[list[Path], list[Path]]:
    files: list[Path] = []
    roots: list[Path] = []
    for path in paths:
        path = path.resolve()
        if path.is_file():
            if path.suffix.lower() == ".skel":
                files.append(path)
        elif path.is_dir():
            roots.append(path)
            pattern = "**/*.skel" if recursive else "*.skel"
            files.extend(path.glob(pattern))
        else:
            print(f"[SKIP] path not found: {path}", file=sys.stderr)

    filtered = []
    for file in sorted(set(files)):
        if GENERATED_RE.search(file.stem):
            print(f"[SKIP] generated file: {file.name}")
            continue
        filtered.append(file)
    return filtered, roots


def convert_one(
    skel: Path,
    roots: list[Path],
    output_dir: Path | None,
    target_version: str,
    emit_fallback: bool,
    overwrite: bool,
) -> list[dict[str, Any]]:
    atlas = find_atlas(skel)
    if atlas is None:
        raise FileNotFoundError(f"missing .atlas for {skel.name}")

    source = skel.read_bytes()
    source_version, _, _ = read_version(source)
    source_tuple = version_tuple(source_version)
    target_tuple = version_tuple(target_version)
    if source_tuple is None or target_tuple is None:
        raise ValueError(f"unsupported version format: {source_version!r} / {target_version!r}")
    if source_tuple[:2] != target_tuple[:2]:
        raise ValueError(
            f"this tool only rewrites within Spine 4.2.x; source={source_version}, target={target_version}"
        )

    print(f"[PARSE] {skel.name} ({source_version})")
    source_info = run_exporter(skel, atlas)
    if source_info.trailing != 0 or source_info.consumed != source_info.size:
        raise ValueError("source parser did not consume the complete file")

    structural = bytearray(source)
    added_groups = split_physics_groups(structural, source_info.ranges)
    split_sections = sum(
        1
        for section in source_info.ranges
        if any(len(group.get("records", [])) > 1 for group in section.get("groups", []))
    )

    versions = [target_version]
    if emit_fallback and target_version != "4.2.8":
        versions.append("4.2.8")

    results = []
    for version in versions:
        data = bytearray(structural)
        replace_version(data, version)

        suffix = f"{version}-compat"
        destination = output_path_for(skel, roots, output_dir, suffix)
        if not overwrite:
            destination = unique_path(destination)
        destination.parent.mkdir(parents=True, exist_ok=True)
        destination.write_bytes(data)

        output_info = run_exporter(destination, atlas)
        if output_info.trailing != 0 or output_info.consumed != output_info.size:
            raise ValueError(f"converted file failed EOF validation: {destination}")
        if (
            source_info.timelines is not None
            and output_info.timelines is not None
            and source_info.timelines != output_info.timelines
        ):
            raise ValueError(
                f"timeline count changed: {source_info.timelines} -> {output_info.timelines}"
            )

        print(
            f"[OK] {destination.name}: {len(data)} bytes, "
            f"split_sections={split_sections}, added_groups={added_groups}, "
            f"timelines={output_info.timelines}"
        )
        results.append(
            {
                "source": str(skel),
                "output": str(destination),
                "sourceVersion": source_version,
                "targetVersion": version,
                "sourceBytes": source_info.size,
                "outputBytes": len(data),
                "splitSections": split_sections,
                "addedPhysicsGroups": added_groups,
                "timelines": output_info.timelines,
                "bones": None,
            }
        )
    return results


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("paths", nargs="+", type=Path, help=".skel files or directories")
    parser.add_argument("--no-recursive", action="store_true", help="do not recurse into directories")
    parser.add_argument("--output-dir", type=Path, default=None, help="write outputs here instead of beside sources")
    parser.add_argument("--target", default="4.2.9", help="target version header (default: 4.2.9)")
    parser.add_argument(
        "--emit-fallback",
        action="store_true",
        help="also emit a 4.2.8 header variant using the same structural conversion",
    )
    parser.add_argument("--overwrite", action="store_true", help="overwrite existing generated files")
    args = parser.parse_args()

    if not shutil.which("neko"):
        print("ERROR: neko was not found in PATH. Install Haxe/Neko or source the Haxe environment.", file=sys.stderr)
        return 127

    files, roots = collect_skel_files(args.paths, recursive=not args.no_recursive)
    if not files:
        print("No source .skel files found.")
        return 1

    report: list[dict[str, Any]] = []
    failures: list[dict[str, str]] = []

    for skel in files:
        try:
            report.extend(
                convert_one(
                    skel,
                    roots,
                    args.output_dir,
                    args.target,
                    args.emit_fallback,
                    args.overwrite,
                )
            )
        except Exception as exc:  # noqa: BLE001 - batch CLI should continue
            print(f"[FAIL] {skel}: {exc}", file=sys.stderr)
            failures.append({"source": str(skel), "error": str(exc)})

    if args.output_dir is not None:
        args.output_dir.mkdir(parents=True, exist_ok=True)
        report_path = args.output_dir / "spine-compat-report.json"
        report_path.write_text(
            json.dumps({"converted": report, "failures": failures}, ensure_ascii=False, indent=2),
            encoding="utf-8",
        )
        print(f"Report: {report_path}")

    print(f"Done: {len(report)} output(s), {len(failures)} failure(s).")
    return 1 if failures else 0


if __name__ == "__main__":
    raise SystemExit(main())
