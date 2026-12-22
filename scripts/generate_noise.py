"""Generate a tileable monochrome grain PNG for Ember Bank glass noise overlay (NB-UI-1.0 §4.3).

Uses only Python standard library modules (no external image packages required).
"""

from __future__ import annotations

import random
import struct
import zlib
from pathlib import Path


def _png_chunk(chunk_type: bytes, data: bytes) -> bytes:
    crc = zlib.crc32(chunk_type + data) & 0xFFFFFFFF
    return struct.pack(">I", len(data)) + chunk_type + data + struct.pack(">I", crc)


def generate_noise_png(output_path: Path, size: int = 128, seed: int = 8) -> None:
    rng = random.Random(seed)
    # Color type 0 (grayscale), 8-bit depth.
    ihdr = struct.pack(">IIBBBBB", size, size, 8, 0, 0, 0, 0)
    rows = bytearray()
    for _ in range(size):
        rows.append(0)  # Filter type 0 (None)
        for _ in range(size):
            # Centered neutral grain; rendered at ~3.5% opacity via widget Opacity.
            val = rng.randint(0, 255)
            rows.append(val)
    idat = zlib.compress(bytes(rows), level=9)

    png = (
        b"\x89PNG\r\n\x1a\n"
        + _png_chunk(b"IHDR", ihdr)
        + _png_chunk(b"IDAT", idat)
        + _png_chunk(b"IEND", b"")
    )
    output_path.parent.mkdir(parents=True, exist_ok=True)
    output_path.write_bytes(png)
    print(f"Generated {output_path} ({size}x{size}, {len(png)} bytes)")


if __name__ == "__main__":
    out = Path(__file__).resolve().parent.parent / "app" / "assets" / "images" / "glass-noise.png"
    generate_noise_png(out)
