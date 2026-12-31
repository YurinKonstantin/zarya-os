"""Render the Zarya OS Plymouth theme assets (boot splash and spinner frames)."""

from pathlib import Path
import math
import random

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont


ROOT = Path(__file__).resolve().parents[1]
OUTPUT = ROOT / "image" / "files" / "usr" / "share" / "plymouth" / "themes" / "zarya"
WIDTH, HEIGHT = 1920, 1080
SPINNER_FRAMES = 24
THROBBER_FRAMES = 30


def find_font(candidates, size):
    for candidate in candidates:
        if Path(candidate).is_file():
            return ImageFont.truetype(candidate, size)
    return ImageFont.load_default()


def draw_centered(draw, text, y, font, fill):
    width = draw.textlength(text, font=font)
    draw.text(((WIDTH - width) / 2, y), text, font=font, fill=fill)
    return width


def draw_spaced_centered(draw, text, y, spacing, font, fill):
    gap = spacing
    widths = [draw.textlength(char, font=font) for char in text]
    total = sum(widths) + gap * (len(text) - 1)
    x = (WIDTH - total) / 2
    for char, width in zip(text, widths):
        draw.text((x, y), char, font=font, fill=fill)
        x += width + gap


def render_watermark():
    rng = random.Random(1245)
    yy, xx = np.mgrid[0:HEIGHT, 0:WIDTH].astype(np.float32)

    # Night-blue gradient, the same palette as the desktop wallpaper.
    top = np.array([6, 13, 27], dtype=np.float32)
    bottom = np.array([15, 35, 56], dtype=np.float32)
    t = (yy / (HEIGHT - 1))[..., None]
    canvas = top + (bottom - top) * t

    # Warm glow around the rising sun on the right.
    glow = np.exp(-(((xx - 1480) / 560) ** 2 + ((yy - 980) / 360) ** 2))
    canvas += glow[..., None] * np.array([92, 43, 12], dtype=np.float32)

    # Low sun arc clipped by the horizon.
    sun = Image.new("L", (WIDTH, HEIGHT), 0)
    ImageDraw.Draw(sun).ellipse((1210, 650, 1770, 1210), fill=235)
    horizon_mask = Image.new("L", (WIDTH, HEIGHT), 255)
    ImageDraw.Draw(horizon_mask).rectangle((0, 820, WIDTH, HEIGHT), fill=0)
    sun = Image.composite(sun, Image.new("L", (WIDTH, HEIGHT), 0), horizon_mask)
    sun = sun.filter(ImageFilter.GaussianBlur(2.0))
    sun_color = np.zeros((HEIGHT, WIDTH, 3), dtype=np.float32)
    for y in range(620, 860):
        k = (y - 620) / 240
        sun_color[y, :, :] = (255 - 35 * k, 155 + 55 * k, 86 + 44 * k)
    alpha = (np.asarray(sun).astype(np.float32) / 255.0)[..., None]
    canvas = canvas * (1.0 - alpha) + sun_color * alpha

    # Horizon line dissolving toward the left.
    line = Image.new("RGB", (WIDTH, HEIGHT), (0, 0, 0))
    line_draw = ImageDraw.Draw(line)
    for x in range(430, WIDTH):
        intensity = min(1.0, (x - 430) / 520.0)
        line_draw.point((x, 820), fill=(int(255 * intensity), int(192 * intensity), int(125 * intensity)))
    line = line.filter(ImageFilter.GaussianBlur(0.7))
    canvas = np.maximum(canvas, np.asarray(line).astype(np.float32))

    # Fine stars, kept away from the sun glow and the wordmark.
    stars = Image.new("RGB", (WIDTH, HEIGHT), (0, 0, 0))
    star_draw = ImageDraw.Draw(stars)
    for _ in range(150):
        x = rng.randrange(0, WIDTH)
        y = rng.randrange(0, 700)
        if 560 < x < 1360 and 240 < y < 660:
            continue
        radius = rng.choice([1, 1, 1, 2])
        brightness = rng.randrange(45, 135)
        star_draw.ellipse((x - radius, y - radius, x + radius, y + radius),
                          fill=(brightness, brightness, min(255, brightness + 18)))
    stars = stars.filter(ImageFilter.GaussianBlur(0.6))
    canvas = np.maximum(canvas, np.asarray(stars).astype(np.float32))

    vignette = np.clip((((xx - WIDTH / 2) / (WIDTH * 0.72)) ** 2 +
                        ((yy - HEIGHT / 2) / (HEIGHT * 0.78)) ** 2), 0, 1)
    canvas *= (1.0 - 0.28 * vignette)[..., None]

    # Subtle deterministic dithering against banding in the dark gradient.
    noise = np.random.default_rng(1245).random((HEIGHT, WIDTH), dtype=np.float32) - 0.5
    canvas += noise[..., None] * 0.7

    image = Image.fromarray(np.clip(canvas, 0, 255).astype(np.uint8), "RGB")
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

    draw_centered(draw, "Zarya OS", 286, title_font, (232, 241, 252))
    draw_spaced_centered(draw, "ЗАРЯ", 468, 15, small_font, (157, 194, 225))
    draw.line((750, 552, 1170, 552), fill=(89, 131, 172), width=2)
    draw_centered(draw, "LINUX DESKTOP", 566, label_font, (98, 135, 170))

    OUTPUT.mkdir(parents=True, exist_ok=True)
    image.save(OUTPUT / "watermark.png", optimize=True)
    print(f"wrote {OUTPUT / 'watermark.png'}")


def render_spinner(prefix, frames, size=96):
    radius = size * 0.34
    dot_radius = size * 0.062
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
            alpha = int(255 * (1.0 - fade) ** 1.7)
            if alpha <= 0:
                continue
            color = (255, int(208 - 70 * fade), int(132 + 70 * fade), alpha)
            x = center + radius * math.cos(angle)
            y = center + radius * math.sin(angle)
            draw.ellipse((x - dot_radius, y - dot_radius, x + dot_radius, y + dot_radius), fill=color)
        target = OUTPUT / f"{prefix}-{frame + 1:04d}.png"
        image.save(target, optimize=True)
    print(f"wrote {frames} {prefix}-*.png frames")


def main():
    render_watermark()
    render_spinner("animation", SPINNER_FRAMES)
    render_spinner("throbber", THROBBER_FRAMES)


if __name__ == "__main__":
    main()
