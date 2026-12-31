"""Render the Zarya OS brand wallpaper used on the login screen and desktop."""

from pathlib import Path
import math
import random

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont


ROOT = Path(__file__).resolve().parents[1]
OUTPUT = ROOT / "image" / "files" / "usr" / "share" / "wallpapers" / "ZaryaOS" / "contents" / "images" / "1920x1080.png"
WIDTH, HEIGHT = 1920, 1080


def find_font(candidates, size):
    for candidate in candidates:
        if Path(candidate).is_file():
            return ImageFont.truetype(candidate, size)
    return ImageFont.load_default()


def main():
    OUTPUT.parent.mkdir(parents=True, exist_ok=True)
    rng = random.Random(1245)
    yy, xx = np.mgrid[0:HEIGHT, 0:WIDTH].astype(np.float32)

    # Night-blue vertical gradient.
    top = np.array([6, 13, 27], dtype=np.float32)
    bottom = np.array([15, 35, 56], dtype=np.float32)
    t = (yy / (HEIGHT - 1))[..., None]
    canvas = top + (bottom - top) * t

    # Wide warmth around the rising sun.
    glow = np.exp(-(((xx - 1500) / 560) ** 2 + ((yy - 980) / 360) ** 2))
    canvas += glow[..., None] * np.array([92, 43, 12], dtype=np.float32)

    # A low sun arc: a warm disc clipped by the horizon.
    sun = Image.new("L", (WIDTH, HEIGHT), 0)
    sun_draw = ImageDraw.Draw(sun)
    sun_color = Image.new("RGB", (WIDTH, HEIGHT))
    sun_color_draw = ImageDraw.Draw(sun_color)
    for y in range(620, 860):
        k = (y - 620) / 240
        color = (
            int(255 - 35 * k),
            int(155 + 55 * k),
            int(86 + 44 * k),
        )
        sun_color_draw.line([(0, y), (WIDTH, y)], fill=color)
    sun_draw.ellipse((1210, 650, 1770, 1210), fill=235)
    horizon_mask = Image.new("L", (WIDTH, HEIGHT), 255)
    ImageDraw.Draw(horizon_mask).rectangle((0, 820, WIDTH, HEIGHT), fill=0)
    sun = Image.composite(sun, Image.new("L", (WIDTH, HEIGHT), 0), horizon_mask)
    sun = sun.filter(ImageFilter.GaussianBlur(2.0))
    canvas = np.asarray(canvas).astype(np.float32)
    sun_rgb = np.asarray(sun_color).astype(np.float32)
    alpha = (np.asarray(sun).astype(np.float32) / 255.0)[..., None]
    canvas = canvas * (1.0 - alpha) + sun_rgb * alpha

    # A clean horizon line dissolving toward the left edge.
    line = Image.new("RGB", (WIDTH, HEIGHT), (0, 0, 0))
    line_draw = ImageDraw.Draw(line)
    for x in range(430, WIDTH):
        intensity = min(1.0, (x - 430) / 520.0)
        line_draw.point((x, 820), fill=(int(255 * intensity), int(192 * intensity), int(125 * intensity)))
    line = line.filter(ImageFilter.GaussianBlur(0.7))
    canvas = np.maximum(canvas, np.asarray(line).astype(np.float32))

    # Fine stars, kept away from the sun glow and the text area.
    stars = Image.new("RGB", (WIDTH, HEIGHT), (0, 0, 0))
    star_draw = ImageDraw.Draw(stars)
    for _ in range(135):
        x = rng.randrange(0, WIDTH)
        y = rng.randrange(0, 650)
        if x < 820 and y > 80:
            continue
        if ((x - 1500) / 560) ** 2 + ((y - 980) / 360) ** 2 < 1.0:
            continue
        radius = rng.choice([1, 1, 1, 2])
        brightness = rng.randrange(45, 135)
        star_draw.ellipse((x - radius, y - radius, x + radius, y + radius), fill=(brightness, brightness, min(255, brightness + 18)))
    stars = stars.filter(ImageFilter.GaussianBlur(0.6))
    canvas = np.maximum(canvas, np.asarray(stars).astype(np.float32))

    # Soft vignette to keep the focus in the middle.
    vignette = np.clip((((xx - WIDTH / 2) / (WIDTH * 0.72)) ** 2 + ((yy - HEIGHT / 2) / (HEIGHT * 0.78)) ** 2), 0, 1)
    canvas *= (1.0 - 0.28 * vignette)[..., None]

    # Dithering suppresses banding in the dark gradient.
    noise = np.array([[rng.random() - 0.5 for _ in range(WIDTH)] for _ in range(HEIGHT)], dtype=np.float32)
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
        92,
    )
    small_font = find_font(
        [
            "C:/Windows/Fonts/segoeui.ttf",
            "/usr/share/fonts/dejavu-sans-fonts/DejaVuSans.ttf",
            "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf",
            "/System/Library/Fonts/Helvetica.ttc",
        ],
        30,
    )

    draw.text((140, 160), "Zarya OS", font=title_font, fill=(232, 241, 252))

    def draw_spaced(text, start_x, y, spacing, font, fill):
        x = start_x
        for char in text:
            draw.text((x, y), char, font=font, fill=fill)
            x += draw.textlength(char, font=font) + spacing

    draw_spaced("ЗАРЯ", 148, 300, 15, small_font, (157, 194, 225))
    draw.line((148, 360, 520, 360), fill=(89, 131, 172), width=2)
    draw.text((148, 378), "LINUX DESKTOP", font=small_font, fill=(98, 135, 170))

    image.save(OUTPUT, optimize=True)
    print(f"wrote {OUTPUT}")


if __name__ == "__main__":
    main()
