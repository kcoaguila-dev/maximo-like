"""Generate soft stylized tiling textures (512px) for the v2 terrain:
grass / dirt / cobble / rock. Toroidal blotches keep them seamless;
everything is blurred and low-contrast (storybook, no pixel grids).
Run: python3 tools/textures/make_textures.py"""
import math
import os
import random

from PIL import Image, ImageDraw, ImageFilter

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..",
                   "assets", "textures")
S = 512


def blotches(base, palette, count, rmin, rmax, seed, alpha=110):
    rnd = random.Random(seed)
    img = base.convert("RGB") if isinstance(base, Image.Image) \
        else Image.new("RGB", (S, S), base)
    layer = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    for _ in range(count):
        x, y = rnd.uniform(0, S), rnd.uniform(0, S)
        r = rnd.uniform(rmin, rmax)
        c = rnd.choice(palette)
        for dx in (-S, 0, S):
            for dy in (-S, 0, S):
                d.ellipse([x + dx - r, y + dy - r * rnd.uniform(0.6, 1.0),
                           x + dx + r, y + dy + r], fill=(*c, alpha))
    layer = layer.filter(ImageFilter.GaussianBlur(6))
    img.paste(Image.alpha_composite(img.convert("RGBA"), layer).convert("RGB"),
              (0, 0))
    return img


def speckle(img, colors, count, seed, rmax=2.2):
    rnd = random.Random(seed)
    d = ImageDraw.Draw(img)
    for _ in range(count):
        x, y = rnd.uniform(0, S), rnd.uniform(0, S)
        r = rnd.uniform(0.6, rmax)
        c = rnd.choice(colors)
        d.ellipse([x - r, y - r, x + r, y + r], fill=c)
    return img


def grass():
    # Deep moody emerald (was a washed-out bright green).
    img = blotches((30, 66, 38), [(22, 52, 30), (38, 80, 44), (26, 60, 34),
                                  (44, 92, 50), (18, 44, 26)],
                   260, 14, 52, seed=11)
    img = speckle(img, [(44, 92, 50), (24, 56, 32), (56, 106, 60)],
                  900, seed=12)
    return img.filter(ImageFilter.GaussianBlur(1.1))


def dirt():
    # Warm readable path brown, enriched against the darker grass.
    img = blotches((116, 80, 48), [(100, 66, 38), (134, 98, 58),
                                   (90, 58, 34), (148, 112, 70)],
                   220, 12, 46, seed=21)
    img = speckle(img, [(156, 124, 88), (84, 58, 36), (110, 84, 56)],
                  900, seed=22)
    return img.filter(ImageFilter.GaussianBlur(1.0))


def cobble():
    rnd = random.Random(31)
    img = Image.new("RGB", (S, S), (56, 54, 60))  # soft mortar
    d = ImageDraw.Draw(img)
    cell = 58
    rows = S // cell + 2
    for gy in range(rows):
        for gx in range(rows):
            off = (cell // 2) if gy % 2 else 0
            cx = gx * cell + off + rnd.uniform(-7, 7)
            cy = gy * cell + cell // 2 + rnd.uniform(-6, 6)
            w = cell * rnd.uniform(0.46, 0.60)
            h = cell * rnd.uniform(0.40, 0.52)
            v = int(rnd.uniform(-14, 16))
            base = (104 + v, 104 + v, 118 + v)
            for dx in (-S, 0, S):
                for dy in (-S, 0, S):
                    # Irregular stone: rounded rect with jittered corners.
                    d.rounded_rectangle(
                        [cx + dx - w, cy + dy - h, cx + dx + w, cy + dy + h],
                        radius=rnd.uniform(10, 20), fill=base)
    # Filler pebbles in the mortar gaps break the grid rhythm.
    for _ in range(260):
        cx, cy = rnd.uniform(0, S), rnd.uniform(0, S)
        w, h = rnd.uniform(4, 11), rnd.uniform(3, 8)
        v = int(rnd.uniform(-10, 12))
        for dx in (-S, 0, S):
            for dy in (-S, 0, S):
                d.ellipse([cx + dx - w, cy + dy - h, cx + dx + w,
                           cy + dy + h], fill=(118 + v, 116 + v, 124 + v))
    img = img.filter(ImageFilter.GaussianBlur(1.3))
    img = blotches(img, [(102, 102, 112), (138, 136, 144)], 90, 10, 30,
                   seed=32, alpha=46)
    return img


def rock_height():
    """Grayscale crag height for the rock albedo + normal map."""
    rnd = random.Random(41)
    img = Image.new("L", (S, S), 128)
    d = ImageDraw.Draw(img)
    y = 0
    while y < S:  # strata bands with STRONG contrast (toroidal in y)
        h = rnd.uniform(18, 44)
        v = int(rnd.uniform(-52, 52))
        d.rectangle([0, y, S, y + h], fill=128 + v)
        if y + h > S:
            d.rectangle([0, 0, S, y + h - S], fill=128 + v)
        y += h
    img = img.filter(ImageFilter.GaussianBlur(3))
    img = blotches(img.convert("RGB"), [(70, 70, 70), (190, 190, 190),
                                        (52, 52, 52)],
                   200, 10, 40, seed=42, alpha=90).convert("L")
    return img.filter(ImageFilter.GaussianBlur(1.0))


def rock():
    # Deep dark indigo-slate, tinted from the crag height field.
    h = rock_height()
    px = h.load()
    img = Image.new("RGB", (S, S))
    out = img.load()
    for yy in range(S):
        for xx in range(S):
            v = px[xx, yy] / 255.0
            out[xx, yy] = (int(26 + 44 * v), int(28 + 46 * v),
                           int(44 + 62 * v))
    img = speckle(img, [(74, 78, 104), (34, 36, 54)], 500, seed=43)
    return img.filter(ImageFilter.GaussianBlur(1.2))


def rock_normal():
    """Sobel normal map from the rock height field (strong relief)."""
    h = rock_height()
    px = h.load()
    img = Image.new("RGB", (S, S))
    out = img.load()
    strength = 2.6
    for yy in range(S):
        for xx in range(S):
            dx = (px[(xx + 1) % S, yy] - px[(xx - 1) % S, yy]) / 255.0
            dy = (px[xx, (yy + 1) % S] - px[xx, (yy - 1) % S]) / 255.0
            nx, ny, nz = -dx * strength, dy * strength, 1.0
            inv = 1.0 / (nx * nx + ny * ny + nz * nz) ** 0.5
            out[xx, yy] = (int((nx * inv * 0.5 + 0.5) * 255),
                           int((ny * inv * 0.5 + 0.5) * 255),
                           int((nz * inv * 0.5 + 0.5) * 255))
    return img


def moon_glow():
    """Soft radial halo sprite for the moon (RGBA, fades to clear)."""
    img = Image.new("RGBA", (256, 256), (0, 0, 0, 0))
    px = img.load()
    for yy in range(256):
        for xx in range(256):
            r = ((xx - 127.5) ** 2 + (yy - 127.5) ** 2) ** 0.5 / 127.5
            a = max(0.0, 1.0 - r) ** 2.2 * 0.55
            px[xx, yy] = (190, 205, 255, int(a * 255))
    return img


def main():
    os.makedirs(OUT, exist_ok=True)
    for name, fn in (("grass", grass), ("dirt", dirt), ("cobble", cobble),
                     ("rock", rock), ("rock_normal", rock_normal),
                     ("moon_glow", moon_glow)):
        p = os.path.join(OUT, f"terrain_{name}.png" if name != "moon_glow"
                         else "moon_glow.png")
        fn().save(p)
        print("TEXTURE", p)


if __name__ == "__main__":
    main()
