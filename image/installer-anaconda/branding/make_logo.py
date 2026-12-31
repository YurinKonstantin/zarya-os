from PIL import Image, ImageDraw, ImageFilter
import random

S = 512
HORIZON = 384
CX, CY = 256, 392
R = 156

# vertical night-sky gradient
sky = Image.new("RGB", (S, S), (0, 0, 0))
px = sky.load()
top = (7, 12, 24)
bottom = (21, 34, 52)
for y in range(S):
    t = y / (S - 1)
    # ease the middle slightly
    r = round(top[0] + (bottom[0] - top[0]) * t)
    g = round(top[1] + (bottom[1] - top[1]) * t)
    b = round(top[2] + (bottom[2] - top[2]) * t)
    for x in range(S):
        px[x, y] = (r, g, b)

# earth below horizon with warm dawn glow near the sun
for y in range(HORIZON, S):
    t = (y - HORIZON) / (S - HORIZON)
    rr = round(45 + (18 - 45) * (t ** 0.55))
    gg = round(32 + (18 - 32) * (t ** 0.55))
    bb = round(28 + (26 - 28) * (t ** 0.55))
    for x in range(S):
        dx = abs(x - CX) / 300.0
        glow = max(0.0, 1.0 - dx)
        r2 = min(255, round(rr + 46 * glow * (1 - t)))
        g2 = min(255, round(gg + 26 * glow * (1 - t)))
        b2 = min(255, round(bb + 8 * glow * (1 - t)))
        px[x, y] = (r2, g2, b2)

img = sky.convert("RGBA")

# soft dawn glow around the sun (above horizon)
glow = Image.new("RGBA", (S, S), (0, 0, 0, 0))
gd = ImageDraw.Draw(glow)
for radius, alpha in ((250, 12), (210, 18), (170, 26), (135, 34)):
    gd.ellipse([CX - radius, CY - radius, CX + radius, CY + radius],
               fill=(255, 172, 74, alpha))
glow = glow.filter(ImageFilter.GaussianBlur(26))
img = Image.alpha_composite(img, glow)

# stars
rng = random.Random(20261227)
stars = Image.new("RGBA", (S, S), (0, 0, 0, 0))
sd = ImageDraw.Draw(stars)
for _ in range(70):
    x = rng.randint(18, S - 18)
    y = rng.randint(18, HORIZON - 40)
    if (x - CX) ** 2 + (y - CY) ** 2 < (R + 30) ** 2:
        continue
    s = rng.choice([1, 1, 1, 2])
    a = rng.randint(70, 190)
    sd.ellipse([x - s, y - s, x + s, y + s], fill=(214, 226, 240, a))
img = Image.alpha_composite(img, stars)

# sun gradient
sun = Image.new("RGBA", (S, S), (0, 0, 0, 0))
sp = sun.load()
for y in range(CY - R, HORIZON + 2):
    t = (y - (CY - R)) / (2 * R)
    r = round(255 + (240 - 255) * t)
    g = round(214 + (154 - 214) * t)
    b = round(138 + (66 - 138) * t)
    for x in range(CX - R, CX + R + 1):
        if (x - CX) ** 2 + (y - CY) ** 2 <= R * R:
            sp[x, y] = (r, g, b, 255)

# clip sun at horizon
clip = Image.new("L", (S, S), 0)
cd = ImageDraw.Draw(clip)
cd.rectangle([0, 0, S, HORIZON - 1], fill=255)
sun.putalpha(Image.composite(sun.getchannel("A"), Image.new("L", (S, S), 0), clip))
img = Image.alpha_composite(img, sun)

# fine horizon line
line = Image.new("RGBA", (S, S), (0, 0, 0, 0))
ld = ImageDraw.Draw(line)
ld.line([0, HORIZON, S, HORIZON], fill=(226, 166, 104, 165), width=2)
img = Image.alpha_composite(img, line)

# rounded square mask
mask = Image.new("L", (S, S), 0)
md = ImageDraw.Draw(mask)
md.rounded_rectangle([0, 0, S - 1, S - 1], radius=104, fill=255)
img.putalpha(mask)

out = img.resize((256, 256), Image.LANCZOS)
out.save(r"work\branding\logo.png")
small = out.resize((32, 32), Image.LANCZOS)
small.save(r"work\branding\logo-32.png")
print("saved", out.size, small.size)
