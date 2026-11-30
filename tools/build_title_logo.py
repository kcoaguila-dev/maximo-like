#!/usr/bin/env python3
"""Cut the GRIMWARDEN title logo out of its black-background JPEG.

Flood-fills the connected black exterior (JPEG noise tolerated via
the fill threshold) into alpha 0, feathers the cut by 1 px,
un-blends the JPEG edge pixels from the black they were blended
with, crops to the logo bounds, and caps the width at 900 px for
WebGL2. Output: assets/ui/title_logo.png (RGBA).
"""
import os

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
SRC = os.path.join(ROOT, "assets", "ui", "title_logo_raw.jpg")
DST = os.path.join(ROOT, "assets", "ui", "title_logo.png")

img = Image.open(SRC).convert("RGB")
w, h = img.size
work = img.copy()
SENT = (255, 0, 255)
for x in range(0, w, 16):
    ImageDraw.floodfill(work, (x, 0), SENT, thresh=32)
    ImageDraw.floodfill(work, (x, h - 1), SENT, thresh=32)
for y in range(0, h, 16):
    ImageDraw.floodfill(work, (0, y), SENT, thresh=32)
    ImageDraw.floodfill(work, (w - 1, y), SENT, thresh=32)
arr = np.asarray(work).astype(np.int32)
bg = np.abs(arr - np.array(SENT)).sum(axis=2) < 12
alpha = np.where(bg, 0, 255).astype(np.uint8)
# 1 px feather, re-tightened so the silhouette stays crisp.
a_img = Image.fromarray(alpha).filter(ImageFilter.GaussianBlur(1.0))
alpha = np.asarray(a_img).astype(np.float32)
alpha = np.clip((alpha - 14.0) * 1.18, 0, 255)
# Decontaminate: edge pixels are logo color blended toward black
# (observed = fg * a + 0 * (1 - a)), so divide the blend back out.
rgb = np.asarray(img).astype(np.float32)
a01 = (alpha / 255.0)[..., None]
rgb = np.where(a01 > 0.02, np.clip(rgb / np.maximum(a01, 0.04), 0, 255), rgb)
out = np.dstack([rgb, alpha]).astype(np.uint8)
img_out = Image.fromarray(out, "RGBA").crop(Image.fromarray(out, "RGBA").getbbox())
if img_out.width > 900:
    img_out = img_out.resize(
        (900, round(img_out.height * 900 / img_out.width)), Image.LANCZOS)
img_out.save(DST)
print(f"title_logo.png: {img_out.width}x{img_out.height}, "
      f"{os.path.getsize(DST)} B, opaque px "
      f"{int((np.asarray(img_out)[..., 3] > 250).sum())}")
