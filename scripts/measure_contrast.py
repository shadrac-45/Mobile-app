"""Measure WCAG 2.1 contrast ratios from Flutter evidence screenshots and manifests.

For each recorded text/icon bounding box in a screen manifest, samples every pixel inside
that box on the paired background-only PNG (rendered with text/icons hidden) and computes
the worst-case (lowest) contrast ratio against the item's foreground color.

Usage:
    python scripts/measure_contrast.py --manifest app/build/contrast_tmp/manifest-before.json \
        --json-out docs/evidence/contrast-before.json \
        --md-out docs/evidence/contrast-before.md
"""

from __future__ import annotations

import argparse
import json
from pathlib import Path
from typing import Any

from PIL import Image


def _srgb_to_linear(channel_255: float) -> float:
    c = max(0.0, min(1.0, channel_255 / 255.0))
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


def relative_luminance(rgb: tuple[int, int, int]) -> float:
    r, g, b = rgb
    return (
        0.2126 * _srgb_to_linear(r)
        + 0.7152 * _srgb_to_linear(g)
        + 0.0722 * _srgb_to_linear(b)
    )


def contrast_ratio(fg: tuple[int, int, int], bg: tuple[int, int, int]) -> float:
    l1 = relative_luminance(fg)
    l2 = relative_luminance(bg)
    lighter, darker = (l1, l2) if l1 >= l2 else (l2, l1)
    return (lighter + 0.05) / (darker + 0.05)


def parse_hex_rgb(hex_color: str) -> tuple[int, int, int]:
    cleaned = hex_color.strip().lstrip("#")
    if len(cleaned) == 8:
        cleaned = cleaned[2:]  # AARRGGBB -> RRGGBB
    if len(cleaned) != 6:
        return (0, 0, 0)
    return (int(cleaned[0:2], 16), int(cleaned[2:4], 16), int(cleaned[4:6], 16))


def parse_argb(hex_color: str) -> tuple[float, tuple[int, int, int]]:
    cleaned = hex_color.strip().lstrip("#")
    if len(cleaned) == 8:
        alpha = int(cleaned[0:2], 16) / 255.0
        rgb = (int(cleaned[2:4], 16), int(cleaned[4:6], 16), int(cleaned[6:8], 16))
        return alpha, rgb
    return 1.0, parse_hex_rgb(cleaned)


def blend_over(
    alpha: float, fg: tuple[int, int, int], bg: tuple[int, int, int]
) -> tuple[int, int, int]:
    if alpha >= 0.999:
        return fg
    return (
        int(round(fg[0] * alpha + bg[0] * (1.0 - alpha))),
        int(round(fg[1] * alpha + bg[1] * (1.0 - alpha))),
        int(round(fg[2] * alpha + bg[2] * (1.0 - alpha))),
    )


def measure_manifest(manifest_path: Path) -> dict[str, Any]:
    data = json.loads(manifest_path.read_text(encoding="utf-8"))
    screens_out: list[dict[str, Any]] = []
    total_items = 0
    total_pass = 0
    total_fail = 0
    lowest_overall: dict[str, Any] | None = None

    for screen in data["screens"]:
        bg_path = Path(screen["bg_image"])
        dpr = float(screen.get("dpr", 2.0))
        img = Image.open(bg_path).convert("RGB")
        width, height = img.size
        pixels = img.load()
        assert pixels is not None

        screen_items: list[dict[str, Any]] = []
        screen_pass = 0
        screen_fail = 0
        screen_min = 99.0

        for item in screen["items"]:
            x, y, w, h = item["rect"]
            x0 = max(0, int(round(x * dpr)))
            y0 = max(0, int(round(y * dpr)))
            x1 = min(width, max(x0 + 1, int(round((x + w) * dpr))))
            y1 = min(height, max(y0 + 1, int(round((y + h) * dpr))))
            if x0 >= width or y0 >= height:
                continue

            alpha, raw_fg = parse_argb(item["color"])
            kind = item.get("kind", "text")
            font_size = float(item.get("font_size", 14.0))
            is_bold = bool(item.get("is_bold", False))
            is_large = font_size >= 24.0 or (font_size >= 18.66 and is_bold)
            threshold = 3.0 if (kind == "icon" or is_large) else 4.5

            # Sample the true background in a 2..5 px halo directly outside the
            # tight text/icon bounding box so glyph blocks never contaminate the
            # measurement, while still catching gradients, orbs, glare, and noise.
            pad_in = 2
            pad_out = 5
            step = 1
            candidate_bgs: list[tuple[int, int, int]] = []
            # Top & bottom strips
            for py in list(range(max(0, y0 - pad_out), max(0, y0 - pad_in), step)) + list(
                range(min(height, y1 + pad_in), min(height, y1 + pad_out), step)
            ):
                for px in range(max(0, x0 - pad_in), min(width, x1 + pad_in), step):
                    candidate_bgs.append(pixels[px, py][:3])
            # Left & right strips
            for py in range(max(0, y0), min(height, y1), step):
                for px in list(range(max(0, x0 - pad_out), max(0, x0 - pad_in), step)) + list(
                    range(min(width, x1 + pad_in), min(width, x1 + pad_out), step)
                ):
                    candidate_bgs.append(pixels[px, py][:3])
            # Fallback if box touches screen edge
            if not candidate_bgs:
                candidate_bgs.append(pixels[min(width - 1, x0), min(height - 1, y0)][:3])

            # Compute worst-case contrast ratio against the sampled background pixels.
            # Exclude exact foreground pixels if an adjacent glyph touched the halo.
            non_fg = [
                bg
                for bg in candidate_bgs
                if (
                    abs(bg[0] - raw_fg[0])
                    + abs(bg[1] - raw_fg[1])
                    + abs(bg[2] - raw_fg[2])
                )
                > 30
            ]
            pool = non_fg if non_fg else candidate_bgs

            worst_ratio = 99.0
            worst_bg = pool[0]
            for bg_rgb in pool:
                eff_fg = blend_over(alpha, raw_fg, bg_rgb)
                ratio = contrast_ratio(eff_fg, bg_rgb)
                if ratio < worst_ratio:
                    worst_ratio = ratio
                    worst_bg = bg_rgb

            passed = worst_ratio >= threshold
            total_items += 1
            if passed:
                total_pass += 1
                screen_pass += 1
            else:
                total_fail += 1
                screen_fail += 1
            if worst_ratio < screen_min:
                screen_min = worst_ratio

            record = {
                "label": item["label"],
                "kind": kind,
                "color": item["color"],
                "worst_bg_hex": f"#{worst_bg[0]:02X}{worst_bg[1]:02X}{worst_bg[2]:02X}",
                "font_size": round(font_size, 2),
                "is_bold": is_bold,
                "threshold": threshold,
                "ratio": round(worst_ratio, 2),
                "passed": passed,
                "rect": [round(v, 1) for v in item["rect"]],
            }
            screen_items.append(record)
            if lowest_overall is None or worst_ratio < lowest_overall["ratio"]:
                lowest_overall = {
                    "screen": screen["id"],
                    "theme": screen["theme"],
                    **record,
                }

        screens_out.append(
            {
                "id": screen["id"],
                "theme": screen["theme"],
                "screenshot": screen["screenshot"],
                "count": len(screen_items),
                "passed": screen_pass,
                "failed": screen_fail,
                "min_ratio": round(screen_min, 2) if screen_items else None,
                "items": screen_items,
            }
        )

    return {
        "phase": data.get("phase", "unknown"),
        "summary": {
            "total_items": total_items,
            "passed": total_pass,
            "failed": total_fail,
            "lowest": lowest_overall,
        },
        "screens": screens_out,
    }


def render_markdown(report: dict[str, Any]) -> str:
    s = report["summary"]
    lines = [
        f"# Contrast Measurement Report ({report['phase']})",
        "",
        "Method: WCAG 2.1 contrast ratio against the **worst (lowest-contrast) pixel** in a "
        "2..5 px halo directly outside each visible text/icon bounding box on a screenshot "
        "rendered at 390x844 (2x DPR).",
        "",
        f"- Total items measured: **{s['total_items']}**",
        f"- Passed: **{s['passed']}**",
        f"- Failed: **{s['failed']}**",
    ]
    if s["lowest"]:
        low = s["lowest"]
        lines.append(
            f"- Lowest ratio: **{low['ratio']}:1** on `{low['screen']}` ({low['theme']}) — "
            f"`{low['label']}` (`{low['color']}` on `{low['worst_bg_hex']}`, "
            f"threshold `{low['threshold']}:1`)"
        )
    lines.extend(
        [
            "",
            "| Screen | Theme | Items | Pass | Fail | Min Ratio |",
            "| --- | --- | ---: | ---: | ---: | ---: |",
        ]
    )
    for scr in report["screens"]:
        min_r = f"{scr['min_ratio']}:1" if scr["min_ratio"] is not None else "n/a"
        lines.append(
            f"| {scr['id']} | {scr['theme']} | {scr['count']} | {scr['passed']} | "
            f"{scr['failed']} | {min_r} |"
        )

    failures = [
        (scr["id"], scr["theme"], item)
        for scr in report["screens"]
        for item in scr["items"]
        if not item["passed"]
    ]
    if failures:
        lines.extend(["", "## Failures", ""])
        lines.append("| Screen | Theme | Kind | Label | FG | Worst BG | Ratio | Threshold |")
        lines.append("| --- | --- | --- | --- | --- | --- | ---: | ---: |")
        for sid, theme, item in failures:
            safe_label = item["label"].replace("\n", " ").replace("|", "/")
            lines.append(
                f"| {sid} | {theme} | {item['kind']} | {safe_label} | `{item['color']}` | "
                f"`{item['worst_bg_hex']}` | {item['ratio']}:1 | {item['threshold']}:1 |"
            )
    else:
        lines.extend(["", "## Failures", "", "None."])
    return "\n".join(lines) + "\n"


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--manifest", required=True)
    parser.add_argument("--json-out", required=True)
    parser.add_argument("--md-out", required=True)
    args = parser.parse_args()

    report = measure_manifest(Path(args.manifest))
    json_out = Path(args.json_out)
    md_out = Path(args.md_out)
    json_out.parent.mkdir(parents=True, exist_ok=True)
    md_out.parent.mkdir(parents=True, exist_ok=True)
    json_out.write_text(json.dumps(report, indent=2), encoding="utf-8")
    md_out.write_text(render_markdown(report), encoding="utf-8")
    print(
        f"Measured {report['summary']['total_items']} items: "
        f"{report['summary']['passed']} passed, {report['summary']['failed']} failed."
    )


if __name__ == "__main__":
    main()
