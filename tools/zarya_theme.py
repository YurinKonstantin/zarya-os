"""Shared light-theme renderer for the Zarya OS wallpaper and boot screen."""

from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont


WIDTH, HEIGHT = 1920, 1080

SKY_TOP = np.array([234, 244, 255], dtype=np.float32)
SKY_MID = np.array([247, 250, 255], dtype=np.float32)
SKY_BOTTOM = np.array([255, 231, 210], dtype=np.float32)
SUN_TOP = np.array([255, 226, 190], dtype=np.float32)
SUN_BOTTOM = np.array([242, 140, 91], dtype=np.float32)

INK = (36, 50, 71)
MUTED = (91, 107, 128)
ACCENT = (198, 110, 67)
RULE = (215, 162, 127)


def find_font(candidates, size):
    for candidate in candidates:
        if Path(candidate).is_file():
            return ImageFont.truetype(candidate, size)
    return ImageFont.load_default()


def smooth_mask(mask, blur=1.1):
    image = Image.fromarray((mask * 255).astype(np.uint8), "L")
    image = image.filter(ImageFilter.GaussianBlur(blur))
    return np.asarray(image).astype(np.float32) / 255.0


def render_light_background():
    """Return the shared 1920x1080 "Light Morning" background as RGB."""
    rng = np.random.default_rng(1245)
    yy, xx = np.mgrid[0:HEIGHT, 0:WIDTH].astype(np.float32)

    # A soft three-stop dawn gradient.  Smoothstep keeps the derivative
    # continuous so the transition does not show a horizontal band.
    t = (yy / (HEIGHT - 1))[..., None]

    def ease(value):
        value = np.clip(value, 0.0, 1.0)
        return value * value * (3.0 - 2.0 * value)

    upper = ease(t / 0.62)
    lower = ease((t - 0.38) / 0.62)
    canvas = (
        SKY_TOP
        + (SKY_MID - SKY_TOP) * upper
        + (SKY_BOTTOM - SKY_MID) * lower
    ).astype(np.float32)

    # Warm haze around the sun without darkening the whole picture.
    glow = np.exp(-(((xx - 1480) / 620) ** 2 + ((yy - 860) / 360) ** 2))
    glow = (glow * 0.30)[..., None]
    canvas = canvas * (1.0 - glow) + np.array([255, 216, 184], dtype=np.float32) * glow

    # The rising sun, clipped later by the soft hills.
    sun = Image.new("L", (WIDTH, HEIGHT), 0)
    ImageDraw.Draw(sun).ellipse((1240, 590, 1720, 1070), fill=255)
    sun = sun.filter(ImageFilter.GaussianBlur(2.2))
    sun_alpha = np.asarray(sun).astype(np.float32)[..., None] / 255.0
    sun_k = np.clip((yy - 590) / 300.0, 0.0, 1.0)[..., None]
    sun_color = SUN_TOP + (SUN_BOTTOM - SUN_TOP) * sun_k
    canvas = canvas * (1.0 - sun_alpha) + sun_color * sun_alpha

    # Two pale-blue hills: the sun and warm horizon stay behind them.
    back_hill = (((xx - 360) / 1320) ** 2 + ((yy - 1500) / 650) ** 2) <= 1.0
    back_alpha = smooth_mask(back_hill)[..., None]
    back_k = np.clip((yy - 860) / 220.0, 0.0, 1.0)[..., None]
    back_color = (
        np.array([213, 228, 244], dtype=np.float32)
        + (np.array([197, 217, 238], dtype=np.float32) - np.array([213, 228, 244], dtype=np.float32)) * back_k
    )
    canvas = canvas * (1.0 - back_alpha) + back_color * back_alpha

    front_hill = (((xx - 1480) / 1700) ** 2 + ((yy - 1600) / 720) ** 2) <= 1.0
    front_alpha = smooth_mask(front_hill)[..., None]
    front_k = np.clip((yy - 900) / 180.0, 0.0, 1.0)[..., None]
    front_color = (
        np.array([185, 209, 233], dtype=np.float32)
        + (np.array([166, 193, 221], dtype=np.float32) - np.array([185, 209, 233], dtype=np.float32)) * front_k
    )
    canvas = canvas * (1.0 - front_alpha) + front_color * front_alpha

    # Very light deterministic dithering against banding.
    noise = rng.random((HEIGHT, WIDTH), dtype=np.float32) - 0.5
    canvas += noise[..., None] * 0.6

    return Image.fromarray(np.clip(canvas, 0, 255).astype(np.uint8), "RGB")
