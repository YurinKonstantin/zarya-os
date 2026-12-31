"""Render the Zarya OS "Light Morning" Plymouth theme assets."""

import math
from pathlib import Path

from PIL import Image, ImageDraw

from zarya_theme import ACCENT, INK, MUTED, RULE, find_font, render_light_background


ROOT = Path(__file__).resolve().parents[1]
OUTPUT = ROOT / "image" / "files" / "usr" / "share" / "plymouth" / "themes" / "zarya"
SPINNER_FRAMES = 24
THROBBER_FRAMES = 30


def draw_centered(draw, text, y, font, fill):
    width = draw.textlength(text, font=font)
    draw.text(((1920 - width) / 2, y), text, font=font, fill=fill)
    return width


def draw_spaced_centered(draw, text, y, spacing, font, fill):
    widths = [draw.textlength(char, font=font) for char in text]
    total = sum(widths) + spacing * (len(text) - 1)
    x = (1920 - total) / 2
    for char, width in zip(text, widths):
        draw.text((x, y), char, font=font, fill=fill)
        x += width + spacing


def render_watermark():
    image = render_light_background()
    draw = ImageDraw.Draw(image)

    title_font = find_font(
        [
            "C:/Windows/Fonts/segoeuib.ttf",
            "/usr/share/fonts/dejavu-sans-fonts/DejaVuSans-Bold.ttf",
            "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf",
            "/System/Library/Fonts/Helvetica.ttc",
        ],
        140,
    )
    small_font = find_font(
        [
            "C:/Windows/Fonts/segoeui.ttf",
            "/usr/share/fonts/dejavu-sans-fonts/DejaVuSans.ttf",
            "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf",
            "/System/Library/Fonts/Helvetica.ttc",
        ],
        42,
    )
    label_font = find_font(
        [
            "C:/Windows/Fonts/segoeui.ttf",
            "/usr/share/fonts/dejavu-sans-fonts/DejaVuSans.ttf",
            "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf",
            "/System/Library/Fonts/Helvetica.ttc",
        ],
        28,
    )

    draw_centered(draw, "Zarya OS", 286, title_font, INK)
    draw_spaced_centered(draw, "ЗАРЯ", 468, 15, small_font, ACCENT)
    draw.line((750, 552, 1170, 552), fill=RULE, width=2)
    draw_centered(draw, "ZARYA DESKTOP", 566, label_font, MUTED)

    OUTPUT.mkdir(parents=True, exist_ok=True)
    image.save(OUTPUT / "watermark.png", optimize=True)
    print(f"wrote {OUTPUT / 'watermark.png'}")


def render_spinner(prefix, frames, size=96):
    radius = size * 0.34
    dot_radius = size * 0.06
    center = size / 2
    dots = 12

    OUTPUT.mkdir(parents=True, exist_ok=True)
    for frame in range(frames):
        image = Image.new("RGBA", (size, size), (0, 0, 0, 0))
        draw = ImageDraw.Draw(image)
        phase = frame / frames * 2 * math.pi
        for index in range(dots):
            angle = phase + index * (2 * math.pi / dots)
            fade = index / (dots - 1)
            alpha = int(255 * (1.0 - fade) ** 1.3)
            if alpha <= 0:
                continue
            color = (
                int(242 - 165 * fade),
                int(140 - 36 * fade),
                int(91 + 52 * fade),
                alpha,
            )
            x = center + radius * math.cos(angle)
            y = center + radius * math.sin(angle)
            draw.ellipse(
                (x - dot_radius, y - dot_radius, x + dot_radius, y + dot_radius),
                fill=color,
            )
        image.save(OUTPUT / f"{prefix}-{frame + 1:04d}.png", optimize=True)
    print(f"wrote {frames} {prefix}-*.png frames")


def main():
    render_watermark()
    render_spinner("animation", SPINNER_FRAMES)
    render_spinner("throbber", THROBBER_FRAMES)


if __name__ == "__main__":
    main()
