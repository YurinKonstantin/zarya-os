"""Render the Zarya OS "Light Morning" wallpaper for login and desktop."""

from pathlib import Path

from PIL import ImageDraw

from zarya_theme import ACCENT, INK, MUTED, RULE, find_font, render_light_background


ROOT = Path(__file__).resolve().parents[1]
OUTPUT = ROOT / "image" / "files" / "usr" / "share" / "wallpapers" / "ZaryaOS" / "contents" / "images" / "1920x1080.png"


def main():
    OUTPUT.parent.mkdir(parents=True, exist_ok=True)
    image = render_light_background()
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

    draw.text((140, 160), "Zarya OS", font=title_font, fill=INK)

    def draw_spaced(text, start_x, y, spacing, font, fill):
        x = start_x
        for char in text:
            draw.text((x, y), char, font=font, fill=fill)
            x += draw.textlength(char, font=font) + spacing

    draw_spaced("ЗАРЯ", 148, 300, 15, small_font, ACCENT)
    draw.line((148, 360, 520, 360), fill=RULE, width=2)
    draw.text((148, 378), "ZARYA DESKTOP", font=small_font, fill=MUTED)

    image.save(OUTPUT, optimize=True)
    print(f"wrote {OUTPUT}")


if __name__ == "__main__":
    main()
