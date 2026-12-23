"""Pictures of AllSet's screens, compared with the ones stored in tests/visual/golden, and an HTML report.

    pip install lupa pillow==12.0.0
    python tests/run_tests.py              # writes tests/visual/out/screens.json (every screen as the code draws it)
    python tests/visual_report.py          # draws them, compares, writes tests/visual/out/report.html
    python tests/visual_report.py --update # takes the new pictures as the golden ones (commit them)
    python tests/visual_report.py --update party-details-borin raid-cache   # only those screens' pictures

The pictures are AllSet's own frames, placed where its code puts them, drawn with simple shapes and colours for the
game's textures (a stand-in, not the game's art). Exit code 1 when a picture differs from its golden one, so a pull
request that changes how a screen looks carries the new pictures, and GitHub shows old and new side by side.
"""
import hashlib
import html
import json
import os
import re
import shutil
import sys

from PIL import Image, ImageChops, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
VIS = os.path.join(HERE, "visual")
OUT = os.path.join(VIS, "out")
GOLDEN = os.path.join(VIS, "golden")
S = 2                       # pixels per game unit: text stays legible
MARGIN = 8

GOLD = (255, 209, 0)
WHITE = (255, 255, 255)
GREY = (128, 128, 128)
FONT_COLOR = {"GameFontNormal": GOLD, "GameFontNormalLarge": GOLD, "GameFontNormalSmall": GOLD, "GameFontNormalLeft": GOLD,
              "GameFontNormalHuge": GOLD, "GameFontDisableSmall": GREY}
CLASS = {"WARRIOR": (199, 156, 110), "PALADIN": (245, 140, 186), "HUNTER": (171, 212, 115), "ROGUE": (255, 245, 105),
         "PRIEST": (255, 255, 255), "SHAMAN": (0, 112, 222), "MAGE": (64, 199, 235), "WARLOCK": (135, 135, 237),
         "DRUID": (255, 125, 10)}
_fonts = {}


def font(size):
    if size not in _fonts:
        _fonts[size] = ImageFont.load_default(size)
    return _fonts[size]


def rgb(c, default=WHITE):
    if not c:
        return default
    return tuple(max(0, min(255, round(float(x) * 255))) for x in c[:3])


def hashed(s):
    d = hashlib.md5(str(s).encode()).digest()
    return (60 + d[0] % 140, 60 + d[1] % 140, 60 + d[2] % 140)


def tga(path):
    name = path.replace("\\", "/").split("/")[-1]
    f = os.path.join(ROOT, "Media", name + ".tga")
    return Image.open(f).convert("RGBA") if os.path.exists(f) else None


class Canvas:
    def __init__(self, nodes):
        rects = [n["rect"] for n in nodes if n.get("rect")]
        self.x0 = min(r[0] for r in rects) - MARGIN
        self.y1 = max(r[3] for r in rects) + MARGIN
        w = max(r[2] for r in rects) + MARGIN - self.x0
        h = self.y1 - (min(r[1] for r in rects) - MARGIN)
        self.img = Image.new("RGBA", (max(1, round(w * S)), max(1, round(h * S))), (34, 36, 42, 255))
        self.unknown = set()

    def box(self, r):
        L, B, R, T = r
        return [round((L - self.x0) * S), round((self.y1 - T) * S), round((R - self.x0) * S) - 1,
                round((self.y1 - B) * S) - 1]

    def layer(self, fn, alpha=1.0):
        """Draw fn(draw) on a layer of its own, laid over with the node's alpha"""
        lay = Image.new("RGBA", self.img.size, (0, 0, 0, 0))
        fn(ImageDraw.Draw(lay))
        if alpha < 1:
            lay.putalpha(lay.getchannel("A").point(lambda a: round(a * alpha)))
        bb = lay.getbbox(alpha_only=True)
        if bb:
            self.img.alpha_composite(lay.crop(bb), dest=bb[:2])

    def paste(self, im, r, alpha=1.0, round_mask=False):
        b = self.box(r)
        w, h = b[2] - b[0] + 1, b[3] - b[1] + 1
        if w <= 0 or h <= 0:
            return
        im = im.resize((w, h), Image.LANCZOS)
        if round_mask:
            m = Image.new("L", (w, h), 0)
            ImageDraw.Draw(m).ellipse([0, 0, w - 1, h - 1], fill=255)
            im.putalpha(ImageChops.multiply(im.getchannel("A"), m))
        if alpha < 1:
            im.putalpha(im.getchannel("A").point(lambda a: round(a * alpha)))
        lay = Image.new("RGBA", self.img.size, (0, 0, 0, 0))
        lay.paste(im, (b[0], b[1]))
        bb = lay.getbbox(alpha_only=True)
        if bb:
            self.img.alpha_composite(lay.crop(bb), dest=bb[:2])

    # --- the node types
    def frame(self, n):
        b, a = self.box(n["rect"]), n.get("alpha", 1)
        tpl = n.get("template")
        if tpl == "ButtonFrameTemplate":
            self.layer(lambda d: d.rectangle(b, fill=(28, 20, 14, 245), outline=(120, 100, 70), width=3 * S // 2), a)
        elif tpl == "UIPanelCloseButton" or n["name"].endswith(".CloseButton"):
            def x(d):
                d.rectangle(b, fill=(150, 20, 15), outline=(220, 180, 60), width=S)
                d.line([b[0] + 3 * S, b[1] + 3 * S, b[2] - 3 * S, b[3] - 3 * S], fill=WHITE, width=S)
                d.line([b[0] + 3 * S, b[3] - 3 * S, b[2] - 3 * S, b[1] + 3 * S], fill=WHITE, width=S)
            self.layer(x, a)
        elif tpl == "UIPanelButtonTemplate":          # the game's red button with a gold rim (grey when off)
            on = not n.get("disabled")
            self.layer(lambda d: d.rounded_rectangle(b, 3 * S, fill=(128, 18, 12) if on else (70, 66, 62),
                                                     outline=(200, 160, 60) if on else (120, 112, 100), width=S), a)
        elif n["name"].endswith(".ScrollBar"):          # the game's scroll bar (UIPanelScrollFrameTemplate): its track
            self.layer(lambda d: d.rectangle(b, fill=(20, 18, 16, 230), outline=(70, 60, 45), width=S // 2 or 1), a)
        elif n["name"].endswith((".ScrollUpButton", ".ScrollDownButton")):     # its buttons: a gold arrow
            up = n["name"].endswith(".ScrollUpButton")

            def arrow(d):
                d.rectangle(b, fill=(60, 15, 10), outline=(150, 120, 60), width=S // 2 or 1)
                cx, cy, r = (b[0] + b[2]) // 2, (b[1] + b[3]) // 2, (b[3] - b[1]) // 4
                tip, base = (cy - r, cy + r) if up else (cy + r, cy - r)
                d.polygon([(cx, tip), (cx - r - S, base), (cx + r + S, base)], fill=GOLD)
            self.layer(arrow, a)
        elif n["name"].endswith(".Inset") or n.get("template") == "InsetFrameTemplate":
            self.layer(lambda d: d.rectangle(b, fill=(14, 12, 10, 220), outline=(70, 60, 45), width=S), a)
        elif n.get("kind") == "PlayerModel" and n.get("modelUnit"):
            def fig(d):
                cx, w = (b[0] + b[2]) // 2, (b[2] - b[0])
                d.ellipse([cx - w // 8, b[1] + 6 * S, cx + w // 8, b[1] + 6 * S + w // 4], fill=(90, 90, 100))
                d.rounded_rectangle([cx - w // 5, b[1] + 8 * S + w // 4, cx + w // 5, b[3] - 70 * S], 8 * S,
                                    fill=(90, 90, 100))
                d.rectangle([cx - w // 6, b[3] - 72 * S, cx - 4 * S, b[3] - 6 * S], fill=(80, 80, 90))
                d.rectangle([cx + 4 * S, b[3] - 72 * S, cx + w // 6, b[3] - 6 * S], fill=(80, 80, 90))
            self.layer(fig, a)
        if n.get("backdrop"):
            bg, border = n.get("bg"), n.get("border")
            fill = rgb(bg) + (round(255 * float(bg[3])),) if bg else None
            line = rgb(border) + (round(255 * float(border[3])),) if border else None
            # the game's dialog background and gold border, when no colour is set over them
            if fill is None and "Background-Dark" in (n.get("bgFile") or ""):
                fill = (12, 10, 8, 235)
            if line is None and "Gold-Border" in (n.get("edgeFile") or ""):
                line = (200, 160, 60, 255)
            edge = 3 if "Gold-Border" in (n.get("edgeFile") or "") else (n.get("edge") or 1)
            self.layer(lambda d: d.rectangle(b, fill=fill, outline=line, width=max(1, round(edge * S))), a)

    def fill(self, n):
        lo, hi, v = n.get("min") or 0, n.get("max"), n.get("value")
        if v is None or not hi or hi == lo:
            return
        L, B, R, T = n["rect"]
        share = max(0.0, min(1.0, (v - lo) / (hi - lo)))
        if share <= 0:
            return
        c = rgb(n.get("color"), (0, 200, 0))
        b = self.box([L, B, L + (R - L) * share, T])

        if "white8x8" in str(n.get("tex") or "").lower():      # a flat fill: one colour at any length
            self.layer(lambda d: d.rectangle(b, fill=c), n.get("alpha", 1))
            return

        def grad(d):
            w = max(1, b[2] - b[0])
            for i in range(b[0], b[2] + 1):      # darker on the left, lighter on the right, like the game's fill
                k = 0.75 + 0.35 * (i - b[0]) / w
                d.line([i, b[1], i, b[3]], fill=tuple(min(255, round(x * k)) for x in c))
        self.layer(grad, n.get("alpha", 1))

    def added(self, n, b, a):
        """A texture added on top (SetBlendMode "ADD": the pointer's light, Mouse.lua): its colour times its alphas
        added to what is below; the game's glow textures (ButtonHilight-Square, CheckButtonHilight) as a bright edge
        or a soft round glow"""
        w, h = b[2] - b[0] + 1, b[3] - b[1] + 1
        c = rgb(n["vertex"]) if n.get("vertex") else WHITE
        k = a * (n["va"] if n.get("va") is not None else 1)
        low = str(n.get("tex") or "").lower()
        lay = Image.new("RGB", (w, h), (0, 0, 0))
        if "white8x8" in low:
            gr = n.get("gradient")
            for i in range(w):
                f = k
                if gr:                                  # HORIZONTAL: from the first colour's alpha to the second's
                    f = a * (gr[1] + (gr[2] - gr[1]) * (i / max(1, w - 1)))
                ImageDraw.Draw(lay).line([i, 0, i, h - 1], fill=tuple(round(x * f) for x in c))
        elif "checkbuttonhilight" in low:               # a soft round glow
            ImageDraw.Draw(lay).ellipse([0, 0, w - 1, h - 1], fill=tuple(round(x * k * 0.45) for x in c))
        else:                                           # a bright inner edge over a faint fill
            d = ImageDraw.Draw(lay)
            d.rectangle([0, 0, w - 1, h - 1], fill=tuple(round(x * k * 0.12) for x in c))
            d.rectangle([0, 0, w - 1, h - 1], outline=tuple(round(x * k * 0.75) for x in c), width=S)
        base = self.img.crop((b[0], b[1], b[0] + w, b[1] + h))
        rgb_ = ImageChops.add(base.convert("RGB"), lay)
        rgb_.putalpha(base.getchannel("A"))
        self.img.paste(rgb_, (b[0], b[1]))

    def tex(self, n):
        b, a = self.box(n["rect"]), n.get("alpha", 1)
        if b[2] < b[0] or b[3] < b[1]:
            return
        if n.get("blend") == "ADD":
            self.added(n, b, a)
            return
        tex, atlas = n.get("tex"), n.get("atlas")
        vert = rgb(n.get("vertex")) if n.get("vertex") else None
        color = n.get("color")
        name = str(atlas or tex or "")
        low = name.lower()
        if n.get("gradient") and low.endswith("white8x8"):      # the game's plain white under a gradient: a colour
            tex, color = None, color or [1, 1, 1, 1]
        if color is not None and not tex and not atlas:
            ca = color[3] if len(color) > 3 and color[3] is not None else 1
            fill = rgb(color) + (round(255 * float(ca)),)
            gr = n.get("gradient")
            if gr and len(gr) > 3:                  # a colour running across it (the party panel's rule's ends):
                k = [x / 255 for x in rgb(gr[3])]   # the texture's colour times the gradient's, its alpha from one
                c_ = tuple(round(x * y) for x, y in zip(rgb(color), k))   # end's to the other's, column by column
                w_, h_ = max(1, b[2] - b[0]), max(1, b[3] - b[1])

                def across(d):
                    if gr[0] == "VERTICAL":         # from the bottom's alpha to the top's, row by row
                        for i in range(b[1], b[3] + 1):
                            f_ = float(ca) * (gr[1] + (gr[2] - gr[1]) * (b[3] - i) / h_)
                            d.line([b[0], i, b[2], i], fill=c_ + (round(255 * f_),))
                        return
                    for i in range(b[0], b[2] + 1):
                        f_ = float(ca) * (gr[1] + (gr[2] - gr[1]) * (i - b[0]) / w_)
                        d.line([i, b[1], i, b[3]], fill=c_ + (round(255 * f_),))
                self.layer(across, a)
                return
            if n.get("masked"):                     # a colour cut round (header A's level disc)
                self.layer(lambda d: d.ellipse(b, fill=fill), a)
            elif n.get("rotation"):                   # turned a quarter: a diamond (the changelog's)
                cx, cy, r = (b[0] + b[2]) / 2, (b[1] + b[3]) / 2, (b[2] - b[0]) * 0.7
                self.layer(lambda d: d.polygon([(cx, cy - r), (cx + r, cy), (cx, cy + r), (cx - r, cy)], fill=fill), a)
            else:
                self.layer(lambda d: d.rectangle(b, fill=fill), a)
            return
        grey = n.get("desaturated")                 # SetDesaturated: drawn in grey
        if n.get("portrait"):
            self.layer(lambda d: d.ellipse(b, fill=(70, 70, 70) if grey else (120, 110, 100), outline=(60, 50, 40),
                                           width=S), a)
            return
        if "interface\\addons\\allset\\media" in low:
            im = tga(name)
            if im and n.get("tc"):                  # cut to its texture coordinates, as the game does
                l_, r_, t_, b_ = n["tc"]
                w_, h_ = im.size
                if r_ > 1 or b_ > 1:                # repeated past its edge ("REPEAT"): tiled, then cut
                    nx, ny = max(1, int(-(-r_ // 1))), max(1, int(-(-b_ // 1)))
                    tiled = Image.new("RGBA", (w_ * nx, h_ * ny))
                    for i in range(nx):
                        for j in range(ny):
                            tiled.paste(im, (i * w_, j * h_))
                    im = tiled
                box = (round(l_ * w_), round(t_ * h_), round(r_ * w_), round(b_ * h_))
                if box[2] > box[0] and box[3] > box[1]:
                    im = im.crop(box)
            if im:
                if vert:                            # tinted by its vertex colour, as the game does
                    r_, g_, b_, a_ = im.split()
                    im = Image.merge("RGBA", (r_.point(lambda v: v * vert[0] // 255), g_.point(lambda v: v * vert[1] // 255),
                                              b_.point(lambda v: v * vert[2] // 255), a_))
                self.paste(im, n["rect"], a, n.get("masked"))
                return
        if "white8x8" in low:
            self.layer(lambda d: d.rectangle(b, fill=vert or WHITE), a)
        elif "char-paperdoll-parts" in low:
            self.layer(lambda d: d.rectangle(b, fill=(58, 56, 54), outline=(30, 28, 26), width=S), a)
        elif "ui-quickslot2" in low:
            pass                                    # the slot button's ring: drawn by the slot frame here
        elif "whiteiconframe" in low:
            self.layer(lambda d: d.rectangle(b, outline=vert or WHITE, width=2 * S), a)
        elif "ui-paperdoll-slot-" in low:
            if n.get("masked"):                     # cut round
                self.layer(lambda d: d.ellipse(b, fill=(24, 22, 20), outline=(70, 66, 60), width=S), a)
            else:
                self.layer(lambda d: d.rectangle(b, fill=(24, 22, 20), outline=(70, 66, 60), width=S), a)
        elif "interface\\icons\\" in low or re.fullmatch(r"\d+(\.0+)?", name):
            c = hashed(name)
            if n.get("desaturated"):            # grey, as SetDesaturated draws it
                c = (sum(c) // 3,) * 3
            if vert:                            # darkened by its vertex colour
                c = tuple(round(x * v / 255) for x, v in zip(c, vert))

            def icon(d):
                d.rectangle(b, fill=c)
                d.polygon([(b[0], b[3]), (b[2], b[1]), (b[2], b[3])], fill=tuple(x // 2 for x in c))
            if n.get("masked"):                     # cut round
                im = Image.new("RGBA", (b[2] - b[0] + 1, b[3] - b[1] + 1), (0, 0, 0, 0))
                d_ = ImageDraw.Draw(im)
                d_.rectangle([0, 0, im.width - 1, im.height - 1], fill=c)
                d_.polygon([(0, im.height - 1), (im.width - 1, 0), (im.width - 1, im.height - 1)], fill=tuple(x // 2 for x in c))
                m = Image.new("L", im.size, 0)
                ImageDraw.Draw(m).ellipse([0, 0, im.width - 1, im.height - 1], fill=255)
                im.putalpha(m)
                lay = Image.new("RGBA", self.img.size, (0, 0, 0, 0))
                lay.paste(im, (b[0], b[1]))
                if a < 1:
                    lay.putalpha(lay.getchannel("A").point(lambda v: round(v * a)))
                self.img.alpha_composite(lay)
            else:
                self.layer(icon, a)
        elif "waypoint-mappin" in low:             # header A's map pin: a gold drop
            def pin(d):
                cx, w = (b[0] + b[2]) / 2, (b[2] - b[0])
                d.ellipse([cx - w * 0.4, b[1], cx + w * 0.4, b[1] + w * 0.8], fill=(230, 180, 60))
                d.polygon([(cx - w * 0.3, b[1] + w * 0.6), (cx + w * 0.3, b[1] + w * 0.6), (cx, b[3])], fill=(230, 180, 60))
                d.ellipse([cx - w * 0.15, b[1] + w * 0.25, cx + w * 0.15, b[1] + w * 0.55], fill=(40, 30, 20))
            self.layer(pin, a)
        elif "tracking\\mailbox" in low or "minimap-mail" in low:   # the envelope
            def env(d):
                d.rectangle(b, fill=(235, 225, 190), outline=(120, 100, 60), width=S)
                d.line([b[0], b[1], (b[0] + b[2]) / 2, (b[1] + b[3]) / 2, b[2], b[1]], fill=(120, 100, 60), width=S)
            self.layer(env, a)
        elif "questionmark" in low:
            self.layer(lambda d: (d.rectangle(b, fill=(40, 40, 40)), d.text(((b[0] + b[2]) / 2, (b[1] + b[3]) / 2), "?",
                                  fill=WHITE, font=font(14 * S), anchor="mm")), a)
        elif "ui-character-info-title" in low:
            self.layer(lambda d: d.rounded_rectangle(b, 6 * S, fill=(46, 34, 22), outline=(150, 120, 70), width=S), a)
        elif "common-button-list-collapseexpand" in low:     # the Statistics tab's header bar
            self.layer(lambda d: d.rounded_rectangle(b, 5 * S, fill=(50, 46, 40), outline=(95, 86, 66), width=S), a)
        elif "common-button-list-plus" in low or "common-button-list-minus" in low:
            def sign(d):
                d.rounded_rectangle(b, 2 * S, fill=(78, 70, 56), outline=(150, 136, 100), width=S)
                cx, cy, r = (b[0] + b[2]) / 2, (b[1] + b[3]) / 2, (b[2] - b[0]) * 0.28
                d.line([cx - r, cy, cx + r, cy], fill=(240, 226, 176), width=2 * S)
                if "plus" in low:
                    d.line([cx, cy - r, cx, cy + r], fill=(240, 226, 176), width=2 * S)
            self.layer(sign, a)
        elif "minimal-scrollbar-track" in low:
            self.layer(lambda d: d.rounded_rectangle(b, 3 * S, fill=(30, 26, 20)), a)
        elif "minimal-scrollbar-small-thumb" in low:
            self.layer(lambda d: d.rounded_rectangle(b, 3 * S, fill=(150, 128, 80)), a)
        elif "minimal-scrollbar-arrow-top" in low or "minimal-scrollbar-arrow-bottom" in low:
            up = "top" in low
            cx = (b[0] + b[2]) / 2
            self.layer(lambda d: d.polygon([(cx, b[1] if up else b[3]), (b[0] + 3 * S, b[3] if up else b[1]),
                                            (b[2] - 3 * S, b[3] if up else b[1])], fill=(200, 170, 90)), a)
        elif "ui-character-info-line-bounce" in low:
            self.layer(lambda d: d.rectangle(b, fill=(255, 240, 200, 18)), a)
        elif "classtrial-" in low and "-ring" in low:
            cls = name.split("-")[1].upper()
            fill = (100, 100, 100) if grey else CLASS.get(cls, GREY)
            self.layer(lambda d: d.ellipse(b, fill=fill + (90,), outline=(200, 160, 70), width=4 * S), a)
        elif "ui-lfg-icon-portraitroles" in low:     # a group frame's role icon: a dark disc in a gold ring
            self.layer(lambda d: d.ellipse(b, fill=(60, 30, 30), outline=(200, 160, 70), width=S), a)
        elif "ui-classes-circles" in low:
            self.layer(lambda d: d.ellipse(b, fill=(85, 85, 85) if grey else (110, 90, 60), outline=(200, 160, 70),
                                           width=2 * S), a)
        elif "bags-greenarrow" in low or "upgradearrow" in low:
            self.layer(lambda d: d.polygon([((b[0] + b[2]) / 2, b[1]), (b[2], (b[1] + b[3]) / 2), (b[0], (b[1] + b[3]) / 2)],
                                           fill=(30, 230, 30)), a)
        elif "tempportraitalphamask" in low or "ui-minimap-background" in low:
            self.layer(lambda d: d.ellipse(b, fill=(20, 20, 20)), a)
        elif "minimap-trackingborder" in low:
            def ring(d):                        # gold, or its vertex colour (the repair hammer's, desaturated and tinted)
                w = b[2] - b[0]
                d.ellipse([b[0], b[1], b[0] + w * 0.6, b[1] + w * 0.6], outline=vert if grey and vert else (200, 170, 80),
                          width=2 * S)
            self.layer(ring, a)
        elif "ui-hud-unitframe" in low or "ui-statusbar" in low:
            if vert:        # a bar's solid tail (the Quest log's open quests): the fill's gradient, in its tint
                def tail(d):
                    w = max(1, b[2] - b[0])
                    for i in range(b[0], b[2] + 1):
                        k = 0.75 + 0.35 * (i - b[0]) / w
                        d.line([i, b[1], i, b[3]], fill=tuple(min(255, round(x * k)) for x in vert))
                self.layer(tail, a)
        elif name:
            self.unknown.add(name)
            c = vert or hashed(name)
            self.layer(lambda d: d.rectangle(b, fill=c + (70,), outline=c + (200,), width=1), a)
        if vert and name and "white8x8" not in low and "whiteiconframe" not in low:
            pass

    def text(self, n):
        L, B, R, T = n["rect"]
        size = float(n.get("size") or 12)
        f = font(round(size * S))
        base = rgb(n.get("color")) if n.get("color") else FONT_COLOR.get(n.get("font") or "", WHITE)
        just = n.get("justify") or "CENTER"
        width = (R - L) * S
        # colour codes into runs, then words into lines no wider than the frame
        runs, col = [], base
        for part in re.split(r"(\|c[0-9a-fA-F]{8}|\|r|\|T[^|]*\|t)", n["text"]):
            if part.startswith("|T"):          # an inline texture: one token as wide as its height, drawn as an icon
                parts_ = part[2:-2].split(":")
                h_ = parts_[1] if len(parts_) > 1 else "0"
                w_ = parts_[2] if len(parts_) > 2 and parts_[2] else h_
                runs.append((ICON + parts_[0] + ICON_H + h_ + ICON_H + w_, col))
            elif part.startswith("|c") and len(part) == 10:
                col = tuple(int(part[i:i + 2], 16) for i in (4, 6, 8))
            elif part == "|r":
                col = base
            elif part:
                runs.append((part, col))
        lines, cur, curw = [], [], 0.0
        space = f.getlength(" ")
        for para_i, para in enumerate(_split_lines(runs)):
            cur, curw = [], 0.0
            for word in para:
                ww = sum(tw(f, t, size) for t, _ in word)
                if cur and n.get("width") and curw + space + ww > width + 1:
                    lines.append(cur)
                    cur, curw = [], 0.0
                cur.append(word)
                curw += (space if len(cur) > 1 else 0) + ww
            lines.append(cur)
        # leading spaces indent the first line, as the game draws them (a tooltip's child rows, "    Durability")
        lead = f.getlength(" " * (len(n["text"]) - len(n["text"].lstrip(" "))))
        lh = round(size * S) + 2 * S
        total = lh * len(lines) - 2 * S
        b = self.box(n["rect"])
        y = b[1] if n.get("valign") == "TOP" else (b[1] + b[3]) / 2 - total / 2
        outline = n.get("outline") and "OUTLINE" in str(n.get("outline"))

        def draw(d):
            yy = y
            for li, line in enumerate(lines):
                lw = sum(tw(f, t, size) for w in line for t, _ in w) + space * max(0, len(line) - 1)
                lw += lead if li == 0 else 0
                x = b[0] if just == "LEFT" else (b[2] - lw if just == "RIGHT" else (b[0] + b[2]) / 2 - lw / 2)
                x += lead if li == 0 else 0
                for word in line:
                    for t, c in word:      # a word in several colours ("|cff40e640AllSet|r,"): its parts side by side
                        if t.startswith(ICON) and "spacer" in t.lower():
                            pass               # the game's empty texture: only its width
                        elif t.startswith(ICON):
                            h = float(t.split(ICON_H)[1]) * S
                            ib = [x, yy + lh / 2 - h / 2 - S, x + h, yy + lh / 2 + h / 2 - S]
                            ic = hashed(t[1:].split(ICON_H)[0])
                            d.rectangle(ib, fill=ic)
                            d.polygon([(ib[0], ib[3]), (ib[2], ib[1]), (ib[2], ib[3])], fill=tuple(v // 2 for v in ic))
                        else:
                            d.text((x, yy), t, fill=c, font=f, stroke_width=S if outline else 0, stroke_fill=(0, 0, 0))
                        x += tw(f, t, size)
                    x += space
                yy += lh
        self.layer(draw, n.get("alpha", 1))

    def line(self, n):
        (x1, y1), (x2, y2) = n["p1"], n["p2"]
        a = self.box([x1, y1, x1 + 1, y1 + 1]), self.box([x2, y2, x2 + 1, y2 + 1])
        c = rgb(n.get("color")) if n.get("color") else WHITE
        w = max(1, round(float(n.get("thickness") or 1) * S))
        self.layer(lambda d: d.line([a[0][0], a[0][1], a[1][0], a[1][1]], fill=c, width=w), n.get("alpha", 1))

    def tooltip(self, n):
        b = self.box(n["rect"])
        self.layer(lambda d: d.rounded_rectangle(b, 4 * S, fill=(8, 8, 20, 240), outline=(150, 150, 160), width=S))

    def draw(self, nodes):
        for n in nodes:
            r = n.get("rect")
            if not r or r[2] - r[0] < 0.5 or r[3] - r[1] < 0.5:
                continue
            getattr(self, n["t"])(n)
        return self.img.convert("RGB")


ICON, ICON_H = "\x01", "\x02"      # an inline texture's token in a text's runs: ICON, file, ICON_H, height, ICON_H, width


def tw(f, t, size):
    """A token's width: an inline texture's, a text's as the font measures it"""
    if t.startswith(ICON):
        return float(t.split(ICON_H)[2] or size) * S
    return f.getlength(t)


def _split_lines(runs):
    """Runs of (text, colour) into paragraphs of words, split at line breaks; a word is a list of (text, colour), as a
    colour code inside a word doesn't break it ("|cff40e640AllSet|r," is one word in two colours)"""
    paras, cur, glued = [], [], False
    for text, c in runs:
        pieces = text.split("\n")
        for i, piece in enumerate(pieces):
            if i > 0:
                paras.append(cur)
                cur, glued = [], False
            for j, w in enumerate(piece.split()):
                if j == 0 and glued and cur and piece[:1] not in (" ", "\t"):
                    cur[-1].append((w, c))
                else:
                    cur.append([(w, c)])
            glued = bool(piece) and piece[-1] not in (" ", "\t")
    paras.append(cur)
    return paras


def render(nodes):
    c = Canvas(nodes)
    return c.draw(nodes), c.unknown


def diff(a, b):
    """The pixels that differ, in red over a darkened copy of the new picture, and how many"""
    if a.size != b.size:
        w, h = max(a.size[0], b.size[0]), max(a.size[1], b.size[1])
        a2, b2 = Image.new("RGB", (w, h), (0, 0, 0)), Image.new("RGB", (w, h), (0, 0, 0))
        a2.paste(a, (0, 0)); b2.paste(b, (0, 0))
        a, b = a2, b2
    mask = ImageChops.difference(a, b).convert("L").point(lambda v: 255 if v > 16 else 0)
    n = sum(1 for v in mask.getdata() if v)
    out = Image.blend(b, Image.new("RGB", b.size, (0, 0, 0)), 0.6)
    out.paste(Image.new("RGB", b.size, (255, 40, 80)), mask=mask)
    return out, n


CSS = """body{margin:0;background:#16181d;color:#e6e6e6;font:14px/1.45 -apple-system,Segoe UI,Arial,sans-serif;padding:24px}
h1{font-size:22px;margin:0 0 4px}.sub{color:#9aa0aa;margin-bottom:16px}h2{font-size:16px;margin:28px 0 8px}
.pills{display:flex;gap:10px;flex-wrap:wrap;margin-bottom:12px}.pill{padding:6px 12px;border-radius:8px;font-weight:600}
.f{background:#4a1d24;color:#ff9aa8}.p{background:#1d3a26;color:#8fe0a5}.s{background:#2c2f36;color:#b8bec8}
.row{display:flex;gap:14px;align-items:flex-start;flex-wrap:wrap}.col h3{margin:0 0 6px;font-size:13px;color:#b8bec8}
.col img{max-width:520px;border:1px solid #333;border-radius:4px}table{border-collapse:collapse;width:100%}
td{padding:6px 10px;border-top:1px solid #2a2d34;vertical-align:top}.t{font-weight:700;width:60px}.tf{color:#ff7d8f}
.tp{color:#7fd896}.grid{display:flex;flex-wrap:wrap;gap:16px}.grid figure{margin:0}.grid img{max-width:360px;border:1px solid #333}
figcaption{font-size:12px;color:#9aa0aa;margin-top:4px;max-width:360px}"""


def main(argv=None, OUT=OUT, GOLDEN=GOLDEN):
    """Draws, compares and reports; returns the exit code. --update takes every new picture as golden and removes
    the golden ones without a screen; --update <screen> ... takes only those screens' pictures and compares the rest"""
    argv = sys.argv[1:] if argv is None else argv
    update = "--update" in argv
    only = set(a for a in argv if a != "--update")
    data = json.load(open(os.path.join(OUT, "screens.json")))
    unknown_ids = sorted(only - set(sc["id"] for sc in data["screens"]))
    if unknown_ids or (only and not update):
        print("No such screen: %s. The screens: %s" % (", ".join(unknown_ids), ", ".join(sc["id"] for sc in data["screens"]))
              if unknown_ids else "Screens are named only with --update")
        return 2
    os.makedirs(GOLDEN, exist_ok=True)
    pics = os.path.join(OUT, "pictures")
    shutil.rmtree(pics, ignore_errors=True)
    os.makedirs(pics)
    changed, same, unknown = [], [], set()
    names = set()
    for sc in data["screens"]:
        img, unk = render(sc["nodes"])
        unknown |= unk
        name = sc["id"] + ".png"
        names.add(name)
        img.save(os.path.join(pics, name), optimize=True)
        gpath = os.path.join(GOLDEN, name)
        if update and (not only or sc["id"] in only):
            img.save(gpath, optimize=True)
            same.append(sc)
            continue
        if not os.path.exists(gpath):
            changed.append((sc, None, None))
            continue
        old = Image.open(gpath).convert("RGB")
        if old.size == img.size and ImageChops.difference(old, img).getbbox() is None:
            same.append(sc)
            continue
        d, n = diff(old, img)
        shutil.copy(gpath, os.path.join(pics, sc["id"] + ".golden.png"))
        d.save(os.path.join(pics, sc["id"] + ".diff.png"), optimize=True)
        changed.append((sc, n, old.size != img.size))
    gone = sorted(f for f in os.listdir(GOLDEN) if f.endswith(".png") and f not in names)
    if update and not only:
        for f in gone:
            os.remove(os.path.join(GOLDEN, f))
        gone = []

    checks = data["checks"]
    failed = [c for c in checks if not c["ok"]]
    p = ['<!doctype html><meta charset="utf-8"><title>AllSet visual check</title><style>%s</style>' % CSS,
         "<h1>AllSet visual check</h1><div class='sub'>%s · %d screens drawn from the real Lua in the test client</div>"
         % (html.escape(data.get("commit", "")), len(data["screens"])),
         "<div class='pills'>",
         "<span class='pill %s'>%d of %d checks failed</span>" % ("f" if failed else "p", len(failed), len(checks)),
         "<span class='pill %s'>%d of %d pictures changed</span>" % ("f" if changed else "p", len(changed), len(data["screens"])),
         ("<span class='pill f'>%d golden pictures without a screen: %s</span>" % (len(gone), html.escape(", ".join(gone))) if gone else ""),
         "</div>"]
    if changed:
        p.append("<h2>Changed pictures</h2>")
        for sc, n, resized in changed:
            p.append("<h3>%s (%s)</h3><div class='sub'>%s</div><div class='row'>" % (html.escape(sc["title"]), sc["id"],
                     "new screen, no golden picture yet" if n is None else
                     "%d pixels differ%s" % (n, ", and its size changed" if resized else "")))
            if n is not None:
                p.append("<div class='col'><h3>golden</h3><img src='pictures/%s.golden.png'></div>" % sc["id"])
            p.append("<div class='col'><h3>this change</h3><img src='pictures/%s.png'></div>" % sc["id"])
            if n is not None:
                p.append("<div class='col'><h3>difference</h3><img src='pictures/%s.diff.png'></div>" % sc["id"])
            p.append("</div>")
    p.append("<h2>Layout and text checks</h2><table>")
    for c in sorted(checks, key=lambda c: c["ok"]):
        p.append("<tr><td class='t %s'>%s</td><td>%s</td></tr>" % ("tp" if c["ok"] else "tf", "PASS" if c["ok"] else "FAIL",
                                                                   html.escape(c["name"])))
    p.append("</table><h2>Every screen</h2><div class='grid'>")
    for sc in data["screens"]:
        p.append("<figure><img src='pictures/%s.png'><figcaption>%s</figcaption></figure>" % (sc["id"], html.escape(sc["title"])))
    p.append("</div>")
    if unknown:
        p.append("<h2>Textures drawn as plain boxes</h2><div class='sub'>%s</div>" % html.escape(", ".join(sorted(unknown))))
    open(os.path.join(OUT, "report.html"), "w").write("".join(p))

    summary = os.environ.get("GITHUB_STEP_SUMMARY")
    lines = ["### AllSet visual check", "",
             "%d of %d layout and text checks failed, %d of %d pictures changed." % (len(failed), len(checks), len(changed), len(data["screens"]))]
    for sc, n, _ in changed:
        lines.append("- %s (`%s`): %s" % (sc["title"], sc["id"], "new" if n is None else "%d pixels differ" % n))
    if changed:
        lines += ["", "The pictures and their differences are in the **visual-report** artifact. If the change is meant, "
                  "run `python tests/visual_report.py --update %s` and commit `tests/visual/golden`."
                  % " ".join(sc["id"] for sc, _, _ in changed)]
    if summary:
        open(summary, "a").write("\n".join(lines) + "\n")
    print("\n".join(lines[2:]))
    print("Report: %s" % os.path.relpath(os.path.join(OUT, "report.html"), ROOT))
    return 1 if changed or gone else 0


if __name__ == "__main__":
    sys.exit(main())
