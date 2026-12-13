#!/usr/bin/env python3
"""
Generate a Retina (@1x + @2x multi-representation TIFF) Finder DMG background
matching the MCP COOP dark Blueprint design system (`#16202A` + `#64B0D6`).
"""

from __future__ import annotations

import argparse
import math
import subprocess
import tempfile
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter, ImageFont

# Logical window dimensions (points) matching scripts/release-dmg.sh
WIDTH_PT = 660
HEIGHT_PT = 420

# Icon center coordinates (points) matching AppleScript icon placement
APP_ICON_CENTER = (185, 224)
APPS_ICON_CENTER = (475, 224)

# Blueprint theme palette (DesignSystem/Tokens/Themes/BlueprintTheme.swift)
BG_TOP = (20, 30, 40)        # #141E28
BG_BOTTOM = (13, 20, 27)     # #0D141B
ACCENT_CYAN = (100, 176, 214)  # #64B0D6
ACCENT_TEAL = (79, 212, 194)   # #4FD4C2
TEXT_PRIMARY = (230, 239, 246) # #E6EFF6
TEXT_MUTED = (136, 160, 181)   # #88A0B5

FONT_MONO_PATH = "/System/Library/Fonts/SFNSMono.ttf"
FONT_SANS_PATH = "/System/Library/Fonts/SFNS.ttf"


def load_font(path: str, size_px: int) -> ImageFont.FreeTypeFont:
    try:
        return ImageFont.truetype(path, size_px)
    except OSError:
        return ImageFont.load_default()


def draw_tracked_text(
    draw: ImageDraw.ImageDraw,
    center_x: float,
    y: float,
    text: str,
    font: ImageFont.FreeTypeFont,
    fill: tuple[int, int, int, int],
    tracking_px: float,
) -> None:
    """Draw horizontally centered text with custom letter-spacing."""
    widths = [draw.textlength(ch, font=font) for ch in text]
    total_w = sum(widths) + tracking_px * max(0, len(text) - 1)
    cursor_x = center_x - total_w / 2.0
    for ch, w in zip(text, widths):
        draw.text((cursor_x, y), ch, font=font, fill=fill)
        cursor_x += w + tracking_px


def draw_dashed_rounded_rect(
    draw: ImageDraw.ImageDraw,
    box: tuple[float, float, float, float],
    radius: float,
    outline: tuple[int, int, int, int],
    width: int,
    dash_len: float,
    gap_len: float,
) -> None:
    """Draw a clean dashed rounded rectangle by sampling its perimeter."""
    x0, y0, x1, y1 = box
    r = min(radius, (x1 - x0) / 2.0, (y1 - y0) / 2.0)

    # Build ordered perimeter polyline
    points: list[tuple[float, float]] = []
    arc_steps = 16

    def add_arc(cx: float, cy: float, start_deg: float, end_deg: float) -> None:
        for i in range(arc_steps + 1):
            ang = math.radians(start_deg + (end_deg - start_deg) * i / arc_steps)
            points.append((cx + r * math.cos(ang), cy + r * math.sin(ang)))

    add_arc(x1 - r, y0 + r, -90, 0)
    add_arc(x1 - r, y1 - r, 0, 90)
    add_arc(x0 + r, y1 - r, 90, 180)
    add_arc(x0 + r, y0 + r, 180, 270)
    points.append(points[0])

    # Walk perimeter and emit dash segments
    cycle = dash_len + gap_len
    dist_accum = 0.0
    for i in range(len(points) - 1):
        ax, ay = points[i]
        bx, by = points[i + 1]
        seg_len = math.hypot(bx - ax, by - ay)
        if seg_len < 1e-6:
            continue
        pos = 0.0
        while pos < seg_len:
            phase = dist_accum % cycle
            if phase < dash_len:
                step = min(dash_len - phase, seg_len - pos)
                t0 = pos / seg_len
                t1 = (pos + step) / seg_len
                draw.line(
                    [
                        (ax + (bx - ax) * t0, ay + (by - ay) * t0),
                        (ax + (bx - ax) * t1, ay + (by - ay) * t1),
                    ],
                    fill=outline,
                    width=width,
                )
            else:
                step = min(cycle - phase, seg_len - pos)
            pos += step
            dist_accum += step


def draw_corner_brackets(
    draw: ImageDraw.ImageDraw,
    box: tuple[float, float, float, float],
    arm: float,
    color: tuple[int, int, int, int],
    width: int,
) -> None:
    x0, y0, x1, y1 = box
    # Top-left
    draw.line([(x0, y0 + arm), (x0, y0), (x0 + arm, y0)], fill=color, width=width)
    # Top-right
    draw.line([(x1 - arm, y0), (x1, y0), (x1, y0 + arm)], fill=color, width=width)
    # Bottom-left
    draw.line([(x0, y1 - arm), (x0, y1), (x0 + arm, y1)], fill=color, width=width)
    # Bottom-right
    draw.line([(x1 - arm, y1), (x1, y1), (x1, y1 - arm)], fill=color, width=width)


def render_canvas(scale: int, version: str, logo_path: Path) -> Image.Image:
    w = WIDTH_PT * scale
    h = HEIGHT_PT * scale
    s = scale

    # 1. Vertical Blueprint gradient
    base = Image.new("RGBA", (w, h), (*BG_TOP, 255))
    grad_draw = ImageDraw.Draw(base)
    for y in range(h):
        t = y / max(1, h - 1)
        r = int(BG_TOP[0] + (BG_BOTTOM[0] - BG_TOP[0]) * t)
        g = int(BG_TOP[1] + (BG_BOTTOM[1] - BG_TOP[1]) * t)
        b = int(BG_TOP[2] + (BG_BOTTOM[2] - BG_TOP[2]) * t)
        grad_draw.line([(0, y), (w, y)], fill=(r, g, b, 255))

    # 2. Subtle ambient Blueprint radial glow behind header & drop flow
    glow = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    glow_draw = ImageDraw.Draw(glow)
    glow_draw.ellipse(
        [140 * s, -40 * s, 520 * s, 260 * s],
        fill=(*ACCENT_CYAN, 26),
    )
    glow_draw.ellipse(
        [360 * s, 120 * s, 590 * s, 340 * s],
        fill=(*ACCENT_TEAL, 18),
    )
    glow = glow.filter(ImageFilter.GaussianBlur(radius=56 * s))
    base = Image.alpha_composite(base, glow)

    # 3. Architectural schematic grid (minor 20pt + major 80pt)
    overlay = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    draw = ImageDraw.Draw(overlay)

    minor_step = 20 * s
    major_step = 80 * s
    minor_color = (168, 196, 220, 12)
    major_color = (100, 176, 214, 24)

    for x in range(0, w, minor_step):
        color = major_color if x % major_step == 0 else minor_color
        draw.line([(x, 0), (x, h)], fill=color, width=max(1, s // 2))
    for y in range(0, h, minor_step):
        color = major_color if y % major_step == 0 else minor_color
        draw.line([(0, y), (w, y)], fill=color, width=max(1, s // 2))

    # Subtle outer blueprint frame + registration crosshairs
    pad = 16 * s
    draw.rectangle(
        [pad, pad, w - pad, h - pad],
        outline=(168, 196, 220, 26),
        width=max(1, s // 2),
    )
    mark = 7 * s
    for cx, cy in [(pad, pad), (w - pad, pad), (pad, h - pad), (w - pad, h - pad)]:
        draw.line([(cx - mark, cy), (cx + mark, cy)], fill=(*ACCENT_CYAN, 110), width=max(1, s))
        draw.line([(cx, cy - mark), (cx, cy + mark)], fill=(*ACCENT_CYAN, 110), width=max(1, s))

    # 4. Header blueprint logo (`web/public/icons/welcome-blueprint.png`)
    if logo_path.exists():
        logo = Image.open(logo_path).convert("RGBA")
        bbox = logo.getbbox()
        if bbox:
            logo = logo.crop(bbox)
        target_h = int(76 * s)
        aspect = logo.width / max(1, logo.height)
        target_w = int(target_h * aspect)
        logo = logo.resize((target_w, target_h), Image.Resampling.LANCZOS)
        # Boost contrast slightly while keeping crisp blueprint white lines
        alpha = logo.getchannel("A").point(lambda a: min(255, int(a * 0.96)))
        logo.putalpha(alpha)
        logo_x = (w - target_w) // 2
        logo_y = int(26 * s)
        overlay.alpha_composite(logo, (logo_x, logo_y))

    # 5. Version & platform technical strip under logo
    sep_y = int(112 * s)
    draw.line(
        [(56 * s, sep_y), (w - 56 * s, sep_y)],
        fill=(168, 196, 220, 32),
        width=max(1, s // 2),
    )
    badge_font = load_font(FONT_MONO_PATH, 10 * s)
    badge_text = f"RELEASE {version.upper()}  ·  MACOS 26+  ·  APPLE SILICON"
    draw_tracked_text(
        draw,
        center_x=w / 2.0,
        y=121 * s,
        text=badge_text,
        font=badge_font,
        fill=(*ACCENT_CYAN, 205),
        tracking_px=1.6 * s,
    )

    # 6. Icon slots (cards framing both Finder icon AND its label cleanly)
    ax, ay = APP_ICON_CENTER[0] * s, APP_ICON_CENTER[1] * s
    bx, by = APPS_ICON_CENTER[0] * s, APPS_ICON_CENTER[1] * s
    slot_half_w = 78 * s
    slot_top = 156 * s
    slot_bottom = 322 * s

    # Left slot: MCP COOP.app blueprint pedestal
    left_box = (ax - slot_half_w, slot_top, ax + slot_half_w, slot_bottom)
    draw.rounded_rectangle(
        left_box,
        radius=20 * s,
        fill=(26, 38, 50, 95),
        outline=(168, 196, 220, 42),
        width=max(1, s),
    )

    # Right slot: Applications drop-target with dashed blueprint outline & corner brackets
    right_box = (bx - slot_half_w, slot_top, bx + slot_half_w, slot_bottom)
    draw.rounded_rectangle(
        right_box,
        radius=20 * s,
        fill=(20, 34, 46, 115),
    )
    draw_dashed_rounded_rect(
        draw,
        right_box,
        radius=20 * s,
        outline=(*ACCENT_CYAN, 115),
        width=max(1, int(1.5 * s)),
        dash_len=7 * s,
        gap_len=5 * s,
    )
    bracket_pad = 7 * s
    draw_corner_brackets(
        draw,
        (
            right_box[0] - bracket_pad,
            right_box[1] - bracket_pad,
            right_box[2] + bracket_pad,
            right_box[3] + bracket_pad,
        ),
        arm=11 * s,
        color=(*ACCENT_CYAN, 175),
        width=max(1, int(1.5 * s)),
    )

    # High-contrast blueprint nameplate pills under Finder's fixed-black icon labels
    label_pill_half_w = 56 * s
    label_pill_y0 = 283 * s
    label_pill_y1 = 307 * s
    for cx in (ax, bx):
        draw.rounded_rectangle(
            (cx - label_pill_half_w, label_pill_y0, cx + label_pill_half_w, label_pill_y1),
            radius=7 * s,
            fill=(220, 232, 242, 240),
            outline=(238, 245, 250, 255),
            width=max(1, s // 2),
        )

    # 7. Center engineering transfer arrow
    arrow_y = int((slot_top + slot_bottom) / 2.0)
    arrow_x0 = int(286 * s)
    arrow_x1 = int(372 * s)
    # Origin node dot
    dot_r = 3.5 * s
    draw.ellipse(
        [arrow_x0 - dot_r, arrow_y - dot_r, arrow_x0 + dot_r, arrow_y + dot_r],
        fill=(*ACCENT_CYAN, 220),
    )
    # Evenly spaced dashed shaft (5 crisp dashes, zero stub before arrowhead)
    head_w = 10 * s
    head_h = 7 * s
    dash_start = arrow_x0 + 11 * s
    dash_end = arrow_x1 - head_w - 7 * s
    num_dashes = 5
    gap = 5 * s
    dash_w = (dash_end - dash_start - gap * (num_dashes - 1)) / num_dashes
    for i in range(num_dashes):
        x_a = dash_start + i * (dash_w + gap)
        x_b = x_a + dash_w
        draw.line(
            [(x_a, arrow_y), (x_b, arrow_y)],
            fill=(*ACCENT_CYAN, 195),
            width=max(1, int(2 * s)),
        )
    # Crisp chevron arrowhead
    draw.line(
        [
            (arrow_x1 - head_w, arrow_y - head_h),
            (arrow_x1, arrow_y),
            (arrow_x1 - head_w, arrow_y + head_h),
        ],
        fill=(*ACCENT_CYAN, 240),
        width=max(1, int(2.2 * s)),
        joint="curve",
    )

    # Label above arrow
    arrow_label_font = load_font(FONT_MONO_PATH, 9 * s)
    draw_tracked_text(
        draw,
        center_x=w / 2.0,
        y=arrow_y - 24 * s,
        text="DRAG TO INSTALL",
        font=arrow_label_font,
        fill=(*TEXT_MUTED, 210),
        tracking_px=1.4 * s,
    )

    # 8. Footer instruction & blueprint reference tags
    footer_y = int(356 * s)
    footer_font = load_font(FONT_SANS_PATH, 12 * s)
    draw_tracked_text(
        draw,
        center_x=w / 2.0,
        y=footer_y,
        text="Drag MCP COOP into Applications to install",
        font=footer_font,
        fill=(*TEXT_PRIMARY, 195),
        tracking_px=0.2 * s,
    )

    meta_font = load_font(FONT_MONO_PATH, 8 * s)
    draw.text((28 * s, 392 * s), "REF. DMG-01", font=meta_font, fill=(*TEXT_MUTED, 130))
    right_meta = "SIGNED · NOTARIZED"
    rm_w = draw.textlength(right_meta, font=meta_font)
    draw.text((w - 28 * s - rm_w, 392 * s), right_meta, font=meta_font, fill=(*TEXT_MUTED, 130))

    return Image.alpha_composite(base, overlay).convert("RGB")


def main() -> None:
    parser = argparse.ArgumentParser(description="Render MCP COOP DMG Retina background.")
    parser.add_argument("--version", default="0.9.0-beta", help="Release version label")
    parser.add_argument(
        "--logo",
        type=Path,
        default=Path("web/public/icons/welcome-blueprint.png"),
        help="Path to header blueprint logo PNG",
    )
    parser.add_argument(
        "--output-tiff",
        type=Path,
        required=True,
        help="Output multi-representation TIFF path (1x + 2x)",
    )
    parser.add_argument(
        "--preview-png",
        type=Path,
        default=None,
        help="Optional @2x preview PNG path for visual inspection",
    )
    args = parser.parse_args()

    args.output_tiff.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix="mcp-coop-dmg-bg-") as tmp_dir:
        tmp = Path(tmp_dir)
        img_1x_path = tmp / "bg_1x.png"
        img_2x_path = tmp / "bg_2x.png"

        # Render natively at 2x for crisp antialiasing, then downsample cleanly for 1x
        img_2x = render_canvas(scale=2, version=args.version, logo_path=args.logo)
        img_1x = img_2x.resize((WIDTH_PT, HEIGHT_PT), Image.Resampling.LANCZOS)

        img_1x.save(img_1x_path, format="PNG", dpi=(72, 72))
        img_2x.save(img_2x_path, format="PNG", dpi=(144, 144))

        if args.preview_png is not None:
            args.preview_png.parent.mkdir(parents=True, exist_ok=True)
            img_2x.save(args.preview_png, format="PNG", dpi=(144, 144))

        subprocess.run(
            [
                "tiffutil",
                "-cathidpicheck",
                str(img_1x_path),
                str(img_2x_path),
                "-out",
                str(args.output_tiff),
            ],
            check=True,
        )


if __name__ == "__main__":
    main()
