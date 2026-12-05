"""The striped tail of a details panel bar (Plain food: the buff food that counts toward its colour, Holger's pick A,
5 Dec 2026), written into Media/ as TGA:

Stripes.tga  256 x 16, white diagonal stripes, 8 px apart, slanting up to the right: the stripes three quarters opaque,
             the gaps a quarter; tinted in the game with the bar's colour and cut (not squeezed) to the tail's width.

Run it after changing the stripes: python scripts/stripes_texture.py
"""
import os
from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
MEDIA = os.path.join(ROOT, "Media")
W, H, PERIOD, STRIPE, ON, OFF = 256, 16, 8, 4, 0.75, 0.25


def stripes():
    im = Image.new("RGBA", (W, H))
    px = im.load()
    for x in range(W):
        for y in range(H):
            cov = 0.0                                   # 4 x 4 samples per pixel, anti-aliased edges
            for sx in range(4):
                for sy in range(4):
                    u = (x + (sx + 0.5) / 4 + y + (sy + 0.5) / 4) % PERIOD
                    cov += 1 if u < STRIPE else 0
            a = OFF + (ON - OFF) * cov / 16
            px[x, y] = (255, 255, 255, round(255 * a))
    return im


if __name__ == "__main__":
    stripes().save(os.path.join(MEDIA, "Stripes.tga"), rle=False)
    print("Stripes", (W, H))
