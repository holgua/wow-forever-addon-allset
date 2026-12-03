"""Draw Media/Silhouette.tga: the details panel's generic figure between the equipment slots, a dark humanoid
silhouette with a dashed grey outline (Holger, 3 Dec 2026). 128 x 256, 32-bit, uncompressed, as the game wants.
Run: python scripts/make_silhouette.py"""
import math, os
from PIL import Image, ImageDraw, ImageFilter

W, H, S = 128, 256, 4                      # drawn 4x larger, then scaled down for smooth edges
big = Image.new("L", (W * S, H * S), 0)
d = ImageDraw.Draw(big)
def P(*pts): return [(x * S, y * S) for x, y in pts]
d.ellipse(P((49, 8), (79, 42)), fill=255)                                     # head
d.polygon(P((58, 40), (70, 40), (71, 50), (57, 50)), fill=255)                # neck
d.polygon(P((36, 54), (92, 54), (86, 128), (42, 128)), fill=255)              # torso
d.ellipse(P((30, 50), (52, 72)), fill=255); d.ellipse(P((76, 50), (98, 72)), fill=255)   # shoulders
d.polygon(P((28, 64), (37, 70), (29, 136), (19, 134)), fill=255)              # left arm, apart from the torso
d.polygon(P((100, 64), (91, 70), (99, 136), (109, 134)), fill=255)            # right arm
d.ellipse(P((16, 130), (31, 148)), fill=255); d.ellipse(P((97, 130), (112, 148)), fill=255)  # hands
d.polygon(P((42, 124), (86, 124), (88, 146), (40, 146)), fill=255)            # hips
d.polygon(P((38, 140), (63, 140), (60, 240), (42, 240)), fill=255)            # left leg
d.polygon(P((65, 140), (90, 140), (86, 240), (68, 240)), fill=255)            # right leg
d.ellipse(P((36, 234), (62, 248)), fill=255); d.ellipse(P((66, 234), (92, 248)), fill=255)  # feet
mask = big.resize((W, H), Image.LANCZOS)
m = mask.load()

band = mask.point(lambda v: 255 if v >= 128 else 0).filter(ImageFilter.MaxFilter(5))   # 2 px around the body
b = band.load()
out = Image.new("RGBA", (W, H), (0, 0, 0, 0))
o = out.load()
for y in range(H):
    for x in range(W):
        a = m[x, y]
        if a >= 128:
            o[x, y] = (20, 20, 26, 230)                                  # the dark body
        elif b[x, y]:
            # the outline just outside it, in dashes: on and off by the angle around the figure's middle
            t = math.atan2((y - H / 2) / 2, x - W / 2) * 60
            if int(t) % 8 < 4:
                o[x, y] = (150, 150, 158, 255)
path = os.path.join(os.path.dirname(__file__), "..", "Media", "Silhouette.tga")
out.save(path)
print("wrote", os.path.normpath(path))
