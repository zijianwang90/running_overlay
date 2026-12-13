#!/usr/bin/env python3
"""Generate the synthetic inputs of the Marketplace reference catalog.

The images are flat colour fields with simple stripes, written with a fixed
zlib level and no metadata chunks so the bytes are reproducible. They contain
no photographs, fonts, logos or third-party artwork.

The template layout repeats the Elapsed Card, adds a bundled `studio.numeric`
whose reference and parameters come from the shipped Race template (styles
use decoder defaults), and embeds the Distance Dot from
`docs/marketplace/reference-sources/`. Component digests come from the app's
own validator, so run `swift build` first.

After regenerating, refresh each manifest's artifact block with
`./scripts/marketplace-catalog.sh describe <release-dir>` and the golden index
with `./scripts/marketplace-catalog.sh update-reference`.
"""

from __future__ import annotations

import base64
import json
import struct
import subprocess
import zlib
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
CATALOG = ROOT / "docs/marketplace/reference-catalog"
SOURCES = ROOT / "docs/marketplace/reference-sources"
APP = ROOT / ".build/debug/RunningOverlay"


def chunk(kind: bytes, payload: bytes) -> bytes:
    return (
        struct.pack(">I", len(payload))
        + kind
        + payload
        + struct.pack(">I", zlib.crc32(kind + payload) & 0xFFFFFFFF)
    )


def png(width: int, height: int, base: tuple[int, int, int], stripe: tuple[int, int, int], period: int) -> bytes:
    rows = bytearray()
    for y in range(height):
        rows.append(0)
        for x in range(width):
            colour = stripe if (x + y) // period % 2 else base
            rows.extend(colour + (255,))
    header = struct.pack(">IIBBBBB", width, height, 8, 6, 0, 0, 0)
    return (
        b"\x89PNG\r\n\x1a\n"
        + chunk(b"IHDR", header)
        + chunk(b"IDAT", zlib.compress(bytes(rows), 9))
        + chunk(b"IEND", b"")
    )


IMAGES = {
    "components/example/elapsed-card/1.0.0/assets/badge.png": (24, 24, (255, 122, 26), (255, 196, 120), 6),
    "components/example/elapsed-card/1.0.0/thumbnail.png": (128, 40, (11, 18, 32), (255, 122, 26), 32),
    "templates/example/open-water/1.0.0/thumbnail.png": (128, 72, (8, 44, 72), (32, 160, 200), 24),
}


def main() -> None:
    for relative, (width, height, base, stripe, period) in IMAGES.items():
        path = CATALOG / relative
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(png(width, height, base, stripe, period))
        print(f"wrote {relative}")
    write_layout()


def digest(package: Path) -> str:
    output = subprocess.run(
        [str(APP), "--component-validate", str(package)],
        check=True, capture_output=True, text=True,
    ).stdout
    return next(line.split(" ", 1)[1] for line in output.splitlines() if line.startswith("Digest: "))


def embedded(package: Path, source: str) -> dict:
    reference = {
        "definition": json.loads((package / "component.json").read_text()),
        "digest": digest(package),
        "source": source,
    }
    reference["id"] = reference["definition"]["id"]
    reference["version"] = reference["definition"]["version"]
    assets = sorted((package / "assets").glob("*")) if (package / "assets").is_dir() else []
    if assets:
        reference["assets"] = {
            f"assets/{path.name}": base64.b64encode(path.read_bytes()).decode() for path in assets
        }
    return reference


def element(reference: dict, x: float, y: float, style: dict, params: dict | None = None) -> dict:
    result = {
        "component": reference,
        "isLocked": False,
        "isVisible": True,
        "opacity": 1,
        "positionX": x,
        "positionY": y,
        "scale": 1,
        "style": style,
        "type": "component",
    }
    if params:
        result["params"] = params
    return result


def write_layout() -> None:
    race = json.loads((ROOT / "Sources/RunningOverlay/Resources/Templates/Race.rotemplate").read_text())
    numeric = next(item for item in race["elements"] if item["component"]["id"] == "studio.numeric")
    style: dict = {}
    card = embedded(CATALOG / "components/example/elapsed-card/1.0.0", "imported")
    dot = embedded(SOURCES / "distance-dot", "project")
    bundled = dict(numeric, style=style)
    bundled.update(positionX=0.72, positionY=0.05, params=dict(numeric["params"], metricId="heartRate"))
    layout = {
        "createdAt": 0,
        "elements": [
            element(card, 0.03, 0.05, style),
            element(card, 0.03, 0.82, style, {"accent": "#20A0C8", "showHeartRate": False}),
            bundled,
            element(dot, 0.72, 0.85, style),
        ],
        "id": "7E57A11E-0000-4000-8000-000000000001",
        "name": "Open Water",
        "referenceResolution": {"height": 1080, "width": 1920},
        "schemaVersion": 2,
        "updatedAt": 0,
    }
    path = CATALOG / "templates/example/open-water/1.0.0/layout.rotemplate"
    path.write_text(json.dumps(layout, indent=2, sort_keys=True, ensure_ascii=False) + "\n")
    print(f"wrote {path.relative_to(CATALOG)}")


if __name__ == "__main__":
    main()
