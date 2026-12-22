"""Extract official Ember Bank brand assets and Android adaptive launcher icons
directly from the user-supplied logo sheet without redesigning or distorting it.

Source: media_1797940710462_f7207a7f.jpg (1600x533)
  - Run 0 (x=58..280,   y=170..343): Blue + orange interlocking diamond emblem
  - Run 1 (x=301..808,  y=177..307): 'Ember' wordmark
  - Run 2 (x=849..1218, y=181..306): 'Bank' wordmark
  - Run 3 (x=1280..1573, y=104..396): Official rounded-square app icon badge
"""

from __future__ import annotations

from collections import deque
from pathlib import Path

from PIL import Image, ImageDraw

SRC_LOGO = Path(
    r"C:\Users\HP\.gemini\antigravity\brain\af589d85-4fd2-426f-adc2-d538b4047adf"
    r"\.user_uploaded\media_1797940710462_f7207a7f.jpg"
)
REPO = Path(__file__).resolve().parent.parent
IMG_DIR = REPO / "app" / "assets" / "images"
RES_DIR = REPO / "app" / "android" / "app" / "src" / "main" / "res"


def _unkey_black(crop: Image.Image, low: int = 16, high: int = 58) -> Image.Image:
    """Convert pure-black background smoothly to alpha with color un-premultiplication."""
    rgb = crop.convert("RGB")
    w, h = rgb.size
    out = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    px_in = rgb.load()
    px_out = out.load()
    assert px_in is not None and px_out is not None
    for y in range(h):
        for x in range(w):
            r, g, b = px_in[x, y]
            mx = max(r, g, b)
            if mx <= low:
                px_out[x, y] = (0, 0, 0, 0)
            elif mx >= high:
                px_out[x, y] = (r, g, b, 255)
            else:
                a = (mx - low) / (high - low)
                px_out[x, y] = (
                    min(255, int(round(r / max(a, 0.2)))),
                    min(255, int(round(g / max(a, 0.2)))),
                    min(255, int(round(b / max(a, 0.2)))),
                    int(round(a * 255)),
                )
    return out


def _trim_alpha(img: Image.Image, pad: int = 8) -> Image.Image:
    bbox = img.getbbox()
    if not bbox:
        return img
    x0 = max(0, bbox[0] - pad)
    y0 = max(0, bbox[1] - pad)
    x1 = min(img.width, bbox[2] + pad)
    y1 = min(img.height, bbox[3] + pad)
    return img.crop((x0, y0, x1, y1))


def _fit_on_canvas(img: Image.Image, cw: int, ch: int, scale: float = 0.90) -> Image.Image:
    max_w = cw * scale
    max_h = ch * scale
    ratio = min(max_w / img.width, max_h / img.height)
    nw = max(1, int(round(img.width * ratio)))
    nh = max(1, int(round(img.height * ratio)))
    resized = img.resize((nw, nh), Image.Resampling.LANCZOS)
    canvas = Image.new("RGBA", (cw, ch), (0, 0, 0, 0))
    canvas.paste(resized, ((cw - nw) // 2, (ch - nh) // 2), resized)
    return canvas


def _extract_badge_icon(src: Image.Image) -> Image.Image:
    """Crop Run 3 (official app icon badge) with clean rounded-square alpha mask."""
    crop = src.crop((1280, 104, 1574, 397)).convert("RGBA")
    size = 512
    resized = crop.resize((size, size), Image.Resampling.LANCZOS)
    # Remove any residual black corner pixels using a clean rounded-square mask.
    mask = Image.new("L", (size, size), 0)
    draw = ImageDraw.Draw(mask)
    draw.rounded_rectangle([2, 2, size - 3, size - 3], radius=108, fill=255)
    out = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    out.paste(resized, (0, 0), mask)
    return out


def _extract_full_bleed_badge(src: Image.Image, size: int = 512) -> Image.Image:
    """Full-bleed square version of the official badge for legacy launcher icons."""
    # Draw edge-to-edge diagonal royal-navy -> electric-cobalt background matching badge.
    bg = Image.new("RGBA", (size, size))
    bpx = bg.load()
    assert bpx is not None
    for y in range(size):
        for x in range(size):
            # Brighter cobalt toward top-right, deep royal navy toward bottom-left.
            t = max(0.0, min(1.0, (x / (size - 1)) * 0.55 + (1.0 - y / (size - 1)) * 0.65 - 0.1))
            r = int(round(2 * (1 - t) + 1 * t))
            g = int(round(6 * (1 - t) + 98 * t))
            b = int(round(79 * (1 - t) + 228 * t))
            bpx[x, y] = (r, g, b, 255)
    ribbon = _extract_white_orange_ribbon(src)
    fg = _fit_on_canvas(ribbon, size, size, scale=0.72)
    bg.alpha_composite(fg)
    return bg


def _extract_white_orange_ribbon(src: Image.Image) -> Image.Image:
    """Extract the white + amber-orange interlocking ribbon from Run 3 via flood-fill
    of the surrounding blue background so white and orange pixels stay crisp."""
    crop = src.crop((1308, 132, 1546, 369)).convert("RGB")
    w, h = crop.size
    px = crop.load()
    assert px is not None

    def is_blue_bg(r: int, g: int, b: int) -> bool:
        # Pure background blue has strong blue dominance over red (b - r > 55).
        return (b - r) > 55 and r < 110

    visited = [[False] * w for _ in range(h)]
    q: deque[tuple[int, int]] = deque()
    for x in range(w):
        for y in (0, h - 1):
            if is_blue_bg(*px[x, y]) and not visited[y][x]:
                visited[y][x] = True
                q.append((x, y))
    for y in range(h):
        for x in (0, w - 1):
            if is_blue_bg(*px[x, y]) and not visited[y][x]:
                visited[y][x] = True
                q.append((x, y))

    # Also seed interior blue hole inside the interlocking ribbon near center.
    cx, cy = w // 2, h // 2
    for dy in range(-12, 13):
        for dx in range(-12, 13):
            nx, ny = cx + dx, cy + dy
            if 0 <= nx < w and 0 <= ny < h and not visited[ny][nx]:
                if is_blue_bg(*px[nx, ny]):
                    visited[ny][nx] = True
                    q.append((nx, ny))

    while q:
        x, y = q.popleft()
        for nx, ny in ((x - 1, y), (x + 1, y), (x, y - 1), (x, y + 1)):
            if 0 <= nx < w and 0 <= ny < h and not visited[ny][nx]:
                if is_blue_bg(*px[nx, ny]):
                    visited[ny][nx] = True
                    q.append((nx, ny))

    out = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    opx = out.load()
    assert opx is not None
    for y in range(h):
        for x in range(w):
            r, g, b = px[x, y]
            if visited[y][x]:
                opx[x, y] = (0, 0, 0, 0)
            else:
                # Feather anti-aliased blue-fringe pixels next to transparent bg.
                br = b - r
                if br > 35 and r < 150:
                    a = max(0.0, min(1.0, (90 - br) / 55.0))
                    # Clamp blue bleed on white/gold fringe edges.
                    if r > g * 0.85:
                        opx[x, y] = (255, min(255, int(g * 1.05)), min(255, int(g * 1.05)), int(a * 255))
                    else:
                        opx[x, y] = (r, g, b, int(a * 255))
                elif r > 200 and g > 195 and b > 190:
                    # Clean bright white pixels on the upper ribbon.
                    opx[x, y] = (r, g, b, 255)
                else:
                    opx[x, y] = (r, g, b, 255)

    return _trim_alpha(out, pad=6)


def main() -> None:
    src = Image.open(SRC_LOGO).convert("RGB")
    IMG_DIR.mkdir(parents=True, exist_ok=True)

    # 1. Official rounded-square app icon badge
    badge = _extract_badge_icon(src)
    badge.save(IMG_DIR / "ember-app-icon.png")

    # 2. Blue + orange diamond emblem (Run 0) with black keyed out
    mark_crop = src.crop((50, 162, 288, 352))
    mark_rgba = _trim_alpha(_unkey_black(mark_crop), pad=6)
    mark_canvas = _fit_on_canvas(mark_rgba, 512, 400, scale=0.92)
    mark_canvas.save(IMG_DIR / "ember-logo-mark.png")

    # 3. White + amber-orange ribbon (from Run 3) for dark/blue splash background
    ribbon_rgba = _extract_white_orange_ribbon(src)
    ribbon_canvas = _fit_on_canvas(ribbon_rgba, 512, 512, scale=0.86)
    ribbon_canvas.save(IMG_DIR / "ember-mark-on-dark.png")

    # 4. Full horizontal lockup (mark + Ember Bank wordmark) with black keyed out
    lockup_crop = src.crop((50, 162, 1228, 352))
    lockup_rgba = _trim_alpha(_unkey_black(lockup_crop), pad=8)
    lockup_rgba.save(IMG_DIR / "ember-logo-lockup.png")

    # 5. Legacy Android launcher icons (full-bleed square badge)
    full_bleed = _extract_full_bleed_badge(src, size=512)
    densities = {
        "mipmap-mdpi": 48,
        "mipmap-hdpi": 72,
        "mipmap-xhdpi": 96,
        "mipmap-xxhdpi": 144,
        "mipmap-xxxhdpi": 192,
    }
    for folder, px_size in densities.items():
        d = RES_DIR / folder
        d.mkdir(parents=True, exist_ok=True)
        full_bleed.resize((px_size, px_size), Image.Resampling.LANCZOS).save(
            d / "ic_launcher.png"
        )

    # 6. Android adaptive icon foreground (432x432, ribbon safely inside 66/108 = 61%)
    fg_dir = RES_DIR / "drawable-xxxhdpi"
    fg_dir.mkdir(parents=True, exist_ok=True)
    adaptive_fg = _fit_on_canvas(ribbon_rgba, 432, 432, scale=0.56)
    adaptive_fg.save(fg_dir / "ic_launcher_foreground.png")

    print("Extracted brand assets and Android launcher icons successfully:")
    for p in sorted(IMG_DIR.glob("ember-*.png")):
        print(f"  {p.relative_to(REPO)} ({p.stat().st_size} bytes)")
    print(f"  {(fg_dir / 'ic_launcher_foreground.png').relative_to(REPO)}")


if __name__ == "__main__":
    main()
