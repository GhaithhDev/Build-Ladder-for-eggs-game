"""
Generates the radial "focus" mask used by ObjectiveIndicator.Focus.Hole (see
tools/GenerateObjectiveIndicatorGui.lua): a large square RGBA PNG that is opaque black
everywhere except a small transparent circle in the middle with a soft edge.

The hole is deliberately tiny compared with the image. The controller never shows the
whole image: it crops a window around the centre (ImageRectOffset/Size) and stretches
that window over the entire screen, so the hole's on-screen size is set by how much of
the image is cropped, and the texture is always magnified (never minified). One plain
quad, no 9-slice tiles - tiles rendered at different scales showed hard edges.

HOLE_SIZE is the source span the controller treats as "one hole size": the clear
centre is ~19% of it and the falloff reaches full opacity at ~48%, matching
Configs/UIEffects/ObjectiveIndicator.FocusBoxScale. The generator stamps HOLE_SIZE and
SIZE on the Hole as attributes so the controller reads them from the template.

Pure Python (zlib + struct), no Pillow needed.

    python tools/focus_mask.py [out.png]

Upload the result as an Image asset (Studio: Asset Manager > Import, or the Studio MCP
upload_image tool) and put the rbxassetid in FOCUS_MASK_IMAGE in the generator.
"""

import struct
import sys
import zlib

SIZE = 1024
HOLE_SIZE = 48  # source px per on-screen hole size (see module docstring)
INNER_RADIUS = 9  # px: fully transparent inside this
OUTER_RADIUS = 23  # px: fully opaque from here out


def smoothstep(edge0: float, edge1: float, x: float) -> float:
    t = max(0.0, min(1.0, (x - edge0) / (edge1 - edge0)))
    return t * t * (3.0 - 2.0 * t)


def build_rows(size: int) -> bytes:
    centre = (size - 1) / 2.0
    rows = bytearray()
    for y in range(size):
        rows.append(0)  # PNG filter type: None
        dy = y - centre
        for x in range(size):
            dx = x - centre
            r = (dx * dx + dy * dy) ** 0.5
            alpha = int(round(255 * smoothstep(INNER_RADIUS, OUTER_RADIUS, r)))
            rows += bytes((0, 0, 0, alpha))
    return bytes(rows)


def chunk(kind: bytes, data: bytes) -> bytes:
    body = kind + data
    return struct.pack(">I", len(data)) + body + struct.pack(">I", zlib.crc32(body) & 0xFFFFFFFF)


def write_png(path: str, size: int) -> None:
    ihdr = struct.pack(">IIBBBBB", size, size, 8, 6, 0, 0, 0)  # 8-bit RGBA
    png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr) + chunk(b"IDAT", zlib.compress(build_rows(size), 9)) + chunk(b"IEND", b"")
    with open(path, "wb") as f:
        f.write(png)


if __name__ == "__main__":
    out = sys.argv[1] if len(sys.argv) > 1 else "focus_mask.png"
    write_png(out, SIZE)
    print(f"wrote {out} ({SIZE}x{SIZE}, hole size {HOLE_SIZE}: clear r={INNER_RADIUS}px, opaque from r={OUTER_RADIUS}px)")
