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
    img = blotches((58, 92, 40), [(44, 74, 30), (74, 110, 48), (50, 84, 34),
                                  (88, 122, 58), (38, 64, 28)],
                   260, 14, 52, seed=11)
    img = speckle(img, [(84, 122, 58), (48, 78, 34), (102, 140, 74)],
                  900, seed=12)
    return img.filter(ImageFilter.GaussianBlur(1.1))


def dirt():
    img = blotches((112, 84, 56), [(96, 70, 44), (128, 100, 66),
                                   (88, 62, 40), (140, 112, 76)],
                   220, 12, 46, seed=21)
    img = speckle(img, [(150, 124, 92), (80, 58, 38), (104, 84, 60)],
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
            base = (122 + v, 120 + v, 128 + v)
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


def rock():
    rnd = random.Random(41)
    img = Image.new("RGB", (S, S), (86, 90, 106))
    d = ImageDraw.Draw(img)
    y = 0
    while y < S:  # soft strata bands (toroidal in y by wrap draw)
        h = rnd.uniform(18, 44)
        v = int(rnd.uniform(-8, 8))
        c = (86 + v, 90 + v, 106 + v)
        d.rectangle([0, y, S, y + h], fill=c)
        if y + h > S:
            d.rectangle([0, 0, S, y + h - S], fill=c)
        y += h
    img = img.filter(ImageFilter.GaussianBlur(3))
    img = blotches(img, [(70, 74, 90), (104, 108, 124), (60, 66, 84)],
                   200, 10, 40, seed=42, alpha=90)
    img = speckle(img, [(104, 108, 124), (68, 72, 88)], 500, seed=43)
    return img.filter(ImageFilter.GaussianBlur(1.2))


def main():
    os.makedirs(OUT, exist_ok=True)
    for name, fn in (("grass", grass), ("dirt", dirt), ("cobble", cobble),
                     ("rock", rock)):
        p = os.path.join(OUT, f"terrain_{name}.png")
        fn().save(p)
        print("TEXTURE", p)


if __name__ == "__main__":
    main()
