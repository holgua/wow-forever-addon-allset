"""The Condition map's pictures (Holger's pick A1, 4 Dec 2026), written into Media/ as TGA:

ConditionField.tga  512 x 256, the map's ground: age across (new on the left, at the age limit on the right), durability
                    up; each point shaded by the condition an item there would have, one smooth blend from deep red
                    through amber to green, rounded where age and durability meet, a soft vignette, rounded corners.
                    Both axes are shares, so the picture is the same for every player and level.
ConditionStrip.tga  512 x 32, the strip for items without durability: the same blend by age alone, round ends.
Glow.tga            64 x 64, a soft white glow, tinted in the game (an item's condition colour).
Ring.tga            64 x 64, a white ring with a black edge, tinted in the game (an item's quality colour).

Run it after changing the age curve: python scripts/condition_map_textures.py
"""
import math
import os
from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
MEDIA = os.path.join(ROOT, "Media")
YELLOW, RED = 50, 70            # PR.AgeWear with the durability rule's default minimum, 30%

# condition 0 to 100 -> colour, the stops of Holger's pick
STOPS = [(0, (0x3a, 0x0a, 0x08)), (15, (0x8a, 0x1e, 0x12)), (30, (0xc8, 0x46, 0x1e)), (42, (0xd9, 0x8a, 0x26)),
         (52, (0xd8, 0xb2, 0x3a)), (68, (0x9c, 0xb8, 0x3e)), (100, (0x3f, 0x8f, 0x3a))]


def age_left(share):
    """100% minus PR.AgeWear for an age that is this share of the age limit"""
    q = 0.25
    if share <= q:
        w = share * YELLOW / q
    elif share <= 2 * q:
        w = YELLOW + (share - q) * (RED - YELLOW) / q
    else:
        w = min(100, RED + (share - 2 * q) * (100 - RED) / (2 * q))
    return 100 - w


def colour(c):
    c = max(0.0, min(100.0, c))
    for (a, ca), (b, cb) in zip(STOPS, STOPS[1:]):
        if c <= b:
            t = (c - a) / (b - a)
            return [ca[i] + (cb[i] - ca[i]) * t for i in range(3)]
    return list(STOPS[-1][1])


def soft_min(a, b, k=5.0):
    """The lower of the two, rounded where they meet"""
    return -k * math.log(math.exp(-a / k) + math.exp(-b / k))


def corner_alpha(x, y, w, h, rx, ry):
    """1 inside a rectangle with elliptic corners rx, ry; anti-aliased edge"""
    cx = min(max(x, rx), w - rx)
    cy = min(max(y, ry), h - ry)
    dx, dy = (x - cx) / rx, (y - cy) / ry
    r = math.hypot(dx, dy)
    edge = 1.0 / min(rx, ry)
    return max(0.0, min(1.0, (1 - r) / edge + 0.5))


def field():
    W, H = 512, 256
    im = Image.new("RGBA", (W, H))
    px = im.load()
    # shown 384 x 180: corners 14 px round
    rx, ry = 14 * W / 384, 14 * H / 180
    for i in range(W):
        s = (i + 0.5) / W
        al = age_left(s)
        u = (i + 0.5) / W * 2 - 1
        for j in range(H):
            d = 100 * (1 - (j + 0.5) / H)
            v = (j + 0.5) / H * 2 - 1
            k = 1 - 0.35 * (u * u + v * v) / 2                  # the vignette
            c = colour(soft_min(al, d))
            a = corner_alpha(i + 0.5, j + 0.5, W, H, rx, ry)
            px[i, j] = tuple(round(x * k) for x in c) + (round(255 * a),)
    return im


def strip():
    W, H = 512, 32
    im = Image.new("RGBA", (W, H))
    px = im.load()
    rx, ry = 11 * W / 384, H / 2                                # shown 384 x 22: round ends
    for i in range(W):
        c = colour(age_left((i + 0.5) / W))
        for j in range(H):
            px[i, j] = tuple(round(x) for x in c) + (round(255 * corner_alpha(i + 0.5, j + 0.5, W, H, rx, ry)),)
    return im


def glow():
    im = Image.new("RGBA", (64, 64))
    px = im.load()
    for i in range(64):
        for j in range(64):
            r = math.hypot(i - 31.5, j - 31.5) / 32
            a = max(0.0, 1 - r) ** 1.6
            px[i, j] = (255, 255, 255, round(255 * a))
    return im


def ring():
    """outer edge black 2 px, the ring white 5 px, inner edge black 1.5 px, transparent inside (the icon shows)"""
    im = Image.new("RGBA", (64, 64))
    px = im.load()
    for i in range(64):
        for j in range(64):
            r = math.hypot(i - 31.5, j - 31.5)
            cov = max(0.0, min(1.0, 32 - r))                    # inside the disc, anti-aliased
            if r < 24.5:
                cov = max(0.0, min(1.0, r - 23.5))
            white = 24.5 + 1.5 < r < 30
            v = 255 if white else 0
            px[i, j] = (v, v, v, round(255 * cov))
    return im


if __name__ == "__main__":
    for name, im in (("ConditionField", field()), ("ConditionStrip", strip()), ("Glow", glow()), ("Ring", ring())):
        im.save(os.path.join(MEDIA, name + ".tga"), rle=False)
        print(name, im.size)
