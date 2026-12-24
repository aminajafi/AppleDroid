#!/usr/bin/env python3
"""Stage and validate the official AppleDroid PNG brand assets."""
from __future__ import annotations

import argparse
import json
import shutil
import struct
from pathlib import Path

PNG_SIGNATURE = b"\x89PNG\r\n\x1a\n"
ASSETS = {
    "RabotecAppIcon": ("RabotecAppIcon.png", "appicon"),
    "RabotecBrandLogo": ("RabotecBrandLogo.png", "image"),
    "RabotecBrandMarkMono": ("RabotecBrandMarkMono.png", "image"),
}


def png_dimensions(path: Path) -> tuple[int, int]:
    with path.open("rb") as stream:
        header = stream.read(24)
    if len(header) != 24 or header[:8] != PNG_SIGNATURE or header[12:16] != b"IHDR":
        raise ValueError(f"{path} is not a valid PNG with an IHDR header")
    return struct.unpack(">II", header[16:24])


def validate_source(path: Path) -> None:
    width, height = png_dimensions(path)
    if (width, height) != (1024, 1024):
        raise ValueError(f"{path} must be 1024x1024; found {width}x{height}")


def write_json(path: Path, value: dict) -> None:
    path.write_text(json.dumps(value, separators=(",", ":")) + "\n", encoding="utf-8")
    # Read it back so malformed generated catalog metadata fails immediately.
    json.loads(path.read_text(encoding="utf-8"))


def stage(branding: Path, assets: Path) -> list[str]:
    legacy_svg = [branding / f"{name}.svg" for name in ASSETS]
    present_legacy = [str(path) for path in legacy_svg if path.exists()]
    if present_legacy:
        raise ValueError("Superseded SVG brand sources must not remain: " + ", ".join(present_legacy))
    staged: list[str] = []
    for name, (filename, kind) in ASSETS.items():
        source = branding / filename
        if not source.is_file():
            raise FileNotFoundError(f"Missing official brand asset: {source}")
        validate_source(source)

        if kind == "appicon":
            target_dir = assets / f"{name}.appiconset"
            target_dir.mkdir(parents=True, exist_ok=True)
            target = target_dir / filename
            shutil.copyfile(source, target)
            write_json(target_dir / "Contents.json", {
                "images": [{
                    "filename": filename,
                    "idiom": "universal",
                    "platform": "ios",
                    "size": "1024x1024",
                }],
                "info": {"author": "xcode", "version": 1},
            })
        else:
            target_dir = assets / f"{name}.imageset"
            target_dir.mkdir(parents=True, exist_ok=True)
            target = target_dir / filename
            shutil.copyfile(source, target)
            write_json(target_dir / "Contents.json", {
                "images": [{"filename": filename, "idiom": "universal"}],
                "info": {"author": "xcode", "version": 1},
            })

        validate_source(target)
        catalog = json.loads((target_dir / "Contents.json").read_text(encoding="utf-8"))
        if catalog["images"][0]["filename"] != filename:
            raise ValueError(f"Asset catalog filename mismatch in {target_dir}")
        staged.append(str(target.relative_to(assets)))

    return staged


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--branding", type=Path, required=True)
    parser.add_argument("--assets", type=Path, required=True)
    args = parser.parse_args()
    for path in stage(args.branding, args.assets):
        print(f"Validated and staged {path}")


if __name__ == "__main__":
    main()
