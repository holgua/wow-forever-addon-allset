"""AllSet's test screens as the game draws them: its fonts, its pictures, its window frames.

    python tests/run_tests.py screens                 # writes tests/visual/out/screens.json (every screen as laid out)
    python scripts/true_pictures.py party-panel ...   # draws those screens (no names: lists them)
    python scripts/true_pictures.py --all
    python scripts/true_pictures.py --numbers         # writes tests/game_sizes.json again (a new client)

The golden pictures (tests/visual_report.py) are drawn with stand-in art, because the repository is public. This script
fetches the game's own files from wago.tools, once, into a folder outside the repository (~/.cache/allset-game-files, or
ALLSET_GAME_FILES), and draws the same screens with them. Its pictures go to Holger only (project files, a private
artifact): it writes nothing inside the repository except the numbers and refuses to run on GitHub.

--out DIR: where the pictures go (default: <temporary folder>/allset-true-pictures). --scale N: pixels per game unit (2).
--screens FILE: another screens.json. --client VERSION: another client than the one tests/game_sizes.json names.

What it still can't show: the 3D character (an empty space), a player's face (a grey disc), what the server knows, and
the tests' made-up icons, which are drawn as the golden pictures draw them. It names every texture it had no file for.

tests/game_sizes.json holds numbers only: how wide each letter is, which font and size each of the game's font objects
has, how large each piece of window art is and which boxes of it are solid. The test client lays every screen out by it.
"""
import argparse
import csv
import html
import json
import os
import re
import struct
import sys
import tempfile
import time
import urllib.error
import urllib.parse
import urllib.request

REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(REPO, "tests"))
from PIL import Image, ImageChops, ImageDraw, ImageFont  # noqa: E402
import visual_report  # noqa: E402

SIZES = os.path.join(REPO, "tests", "game_sizes.json")
WAGO = "https://wago.tools"
FACES = {"FRIZQT__": 615960, "MORPHEUS": 615962, "ARIALN": 615958}      # the font files by their FileDataID

# The game's font objects AllSet or its tests use: face, size, and how its letters stand out: the colour of the shadow
# one unit right and down, "OUTLINE", or None (Blizzard_Fonts_Shared, Shared/FontStyles.xml, GameFontStyles.xml and
# Fonts.xml, the roman alphabet)
BLACK = [0, 0, 0]
FONTS = {
    "GameFontNormal": ("FRIZQT__", 12, BLACK), "GameFontHighlight": ("FRIZQT__", 12, BLACK),
    "GameFontDisable": ("FRIZQT__", 12, BLACK), "GameFontNormalLeft": ("FRIZQT__", 12, BLACK),
    "GameFontNormalSmall": ("FRIZQT__", 10, BLACK), "GameFontHighlightSmall": ("FRIZQT__", 10, BLACK),
    "GameFontDisableSmall": ("FRIZQT__", 10, BLACK), "GameFontNormalLarge": ("FRIZQT__", 16, BLACK),
    "GameFontHighlightLarge": ("FRIZQT__", 16, BLACK), "GameFontNormalHuge": ("FRIZQT__", 20, BLACK),
    "GameTooltipText": ("FRIZQT__", 12, None), "GameTooltipTextSmall": ("FRIZQT__", 10, None),
    "GameTooltipHeaderText": ("FRIZQT__", 14, None), "NumberFontNormal": ("ARIALN", 14, "OUTLINE"),
    "NumberFontNormalSmall": ("ARIALN", 12, "OUTLINE"), "ChatFontNormal": ("ARIALN", 14, BLACK),
    "QuestTitleFont": ("MORPHEUS", 18, [0.49, 0.35, 0.05]), "QuestFont": ("FRIZQT__", 13, None),
    "QuestFontNormalSmall": ("FRIZQT__", 12, None)}

# The atlases AllSet asks the game for (C_Texture.GetAtlasInfo, SetAtlas) and the window templates' own
ATLASES = [
    "UI-Frame-PortraitMetal-CornerTopLeft", "UI-Frame-Metal-CornerTopLeft", "UI-Frame-Metal-CornerTopRight",
    "UI-Frame-Metal-CornerBottomLeft", "UI-Frame-Metal-CornerBottomRight", "_UI-Frame-Metal-EdgeTop",
    "_UI-Frame-Metal-EdgeBottom", "!UI-Frame-Metal-EdgeLeft", "!UI-Frame-Metal-EdgeRight", "UI-Frame-InnerTopLeft",
    "UI-Frame-InnerTopRight", "UI-Frame-InnerBotLeftCorner", "UI-Frame-InnerBotRight", "_UI-Frame-InnerTopTile",
    "_UI-Frame-InnerBotTile", "!UI-Frame-InnerLeftTile", "!UI-Frame-InnerRightTile", "_UI-Frame-TopTileStreaks",
    "RedButton-Exit", "common-sidetab", "common-sidetab-selected", "common-sidetab-hover", "common-sidetab-mask",
    "common-button-list-collapseExpand", "common-button-list-plus", "common-button-list-minus",
    "minimal-scrollbar-arrow-top", "minimal-scrollbar-arrow-bottom", "!minimal-scrollbar-track-middle",
    "minimal-scrollbar-small-thumb-middle", "UI-Character-Info-Title", "UI-Character-Info-Line-Bounce",
    "UI-Character-Info-GearSlot", "UI-HUD-CoolDownManager-Mask", "ui-hud-minimap-mail-up", "bags-greenarrow",
    "ClassTrial-Druid-Ring", "ClassTrial-Hunter-Ring", "ClassTrial-Mage-Ring", "ClassTrial-Paladin-Ring",
    "ClassTrial-Priest-Ring", "ClassTrial-Rogue-Ring", "ClassTrial-Shaman-Ring", "ClassTrial-Warlock-Ring",
    "ClassTrial-Warrior-Ring"]


# ----- Asking for the game's files -----

class GameFiles:
    """The game's files of one client, each fetched once into a folder outside the repository"""

    def __init__(self, client, folder=None):
        self.client = client
        self.folder = os.path.join(folder or os.environ.get("ALLSET_GAME_FILES")
                                   or os.path.join(os.path.expanduser("~"), ".cache", "allset-game-files"), client)
        if inside(self.folder, REPO):
            raise SystemExit("The game's files must stay out of the repository: %s" % self.folder)
        os.makedirs(self.folder, exist_ok=True)
        self._images, self._ids = {}, None
        self.elements = {r["Name"].lower(): r["ID"] for r in self.table("UiTextureAtlasElement")}
        self.sheets = {r["ID"]: r for r in self.table("UiTextureAtlas")}
        self.slices = {r["UiTextureAtlasElementID"]: [int(r[k]) for k in ("Left", "Top", "Right", "Bottom")]
                       for r in self.table("UiTextureAtlasElementSliceData")}
        self.members = {}
        for r in self.table("UiTextureAtlasMember"):
            self.members.setdefault(r["UiTextureAtlasElementID"], []).append(r)

    def get(self, name, url, missing_ok=False):
        """The path of a file, fetched when it isn't there yet; with missing_ok an empty one when the server has none"""
        path = os.path.join(self.folder, name)
        if not os.path.exists(path):
            try:
                data = fetch(url)
            except urllib.error.HTTPError as e:
                if e.code not in (400, 404) or not missing_ok:
                    raise
                data = b""                              # the client has no such file: some test data makes IDs up
            with open(path + ".part", "wb") as f:
                f.write(data)
            os.replace(path + ".part", path)
        return path

    def table(self, name):
        path = self.get(name + ".csv", "%s/db2/%s/csv?build=%s" % (WAGO, name, self.client))
        if not os.path.getsize(path):                       # every client has the tables asked for: the server failed
            os.remove(path)
            raise SystemExit("wago.tools gave no table %s" % name)
        with open(path, encoding="utf-8", newline="") as f:
            return list(csv.DictReader(f))

    def forget_missing(self):
        """Forget every file and name the server didn't have, so that they are asked for once more"""
        for name in os.listdir(self.folder):
            if not os.path.getsize(os.path.join(self.folder, name)):
                os.remove(os.path.join(self.folder, name))
        self._ids = {k: v for k, v in (self._ids or {}).items() if v is not None}
        with open(os.path.join(self.folder, "names.json"), "w") as f:
            json.dump(self._ids, f, indent=1, sort_keys=True)

    def file(self, fdid):
        return self.get(str(fdid), "%s/api/casc/%s?version=%s" % (WAGO, fdid, self.client), missing_ok=True)

    def file_id(self, path):
        """The FileDataID of Interface\\... as the client names it, or None"""
        ids = os.path.join(self.folder, "names.json")
        if self._ids is None:
            self._ids = json.load(open(ids)) if os.path.exists(ids) else {}
        key = path.lower().replace("\\", "/")
        key = key if key.endswith((".blp", ".tga")) else key + ".blp"
        if key not in self._ids:
            page = fetch("%s/files?product=wowf&search=%s" % (WAGO, urllib.parse.quote(key))).decode("utf-8")
            m = re.search(r'data-page="([^"]*)"', page)
            found = json.loads(html.unescape(m.group(1)))["props"]["files"]["data"] if m else []
            self._ids[key] = next((x["fdid"] for x in found if x["filename"] == key), None)
            with open(ids, "w") as f:
                json.dump(self._ids, f, indent=1, sort_keys=True)
        return self._ids[key]

    def image(self, fdid):
        """A picture of the game's, or None when the client has none by that ID"""
        if fdid not in self._images:
            self._images[fdid] = picture(self.file(fdid))
        return self._images[fdid]

    def member(self, atlas):
        """The atlas as Forever draws it: Forever's own art (atlas set 1, "-c60") before the shared one, the sharp
        version ("-2x") before the plain one"""
        rows = self.members.get(self.elements.get(atlas.lower()), [])
        return max(rows, default=None, key=lambda r: (self.sheets[r["UiTextureAtlasID"]]["UiTextureAtlasSetID"] == "1",
                                                      r["CommittedName"].lower().endswith("-2x")))

    def margins(self, name):
        """The margins of an atlas the game stretches between its corners ([left, top, right, bottom] in units), or None"""
        return self.slices.get(self.elements.get((name or "").lower()))

    def atlas(self, name):
        """An atlas's picture and its size in game units, or None"""
        r = self.member(name)
        sheet = r and self.image(self.sheets[r["UiTextureAtlasID"]]["FileDataID"])
        if not sheet:
            return None
        im = sheet.crop(tuple(int(r["Committed" + k]) for k in ("Left", "Top", "Right", "Bottom")))
        k = 2 if r["CommittedName"].lower().endswith("-2x") else 1
        return im, (int(r["OverrideWidth"]) or im.width / k, int(r["OverrideHeight"]) or im.height / k)


PAUSE, ASKS, FAULTS = 60, 20, 6     # seconds to wait when the server says "too many requests" without saying how long; how
_hold = 0.0                         # often to try then, and after a fault. Nobody asks before _hold (time.monotonic())


def wait_for(headers):
    """The seconds a "too many requests" answer asks for: its Retry-After, at least 1 and at most 5 minutes, else PAUSE"""
    said = (headers.get("Retry-After") or "").strip()
    return min(max(int(said), 1), 300) if said.isdigit() else PAUSE


def fetch(url):
    """What an address holds; nothing when it has no such file. A server that says "too many requests" is left alone as
    long as it asks, by every thread"""
    global _hold
    broken = 0
    for ask in range(ASKS):
        while time.monotonic() < _hold:
            time.sleep(min(1, max(0, _hold - time.monotonic())))
        try:
            request = urllib.request.Request(url, headers={"User-Agent": "Mozilla/5.0 (compatible; true_pictures.py)"})
            with urllib.request.urlopen(request, timeout=60) as answer:
                return answer.read()
        except urllib.error.HTTPError as e:
            if e.code in (404, 500):
                return b""
            if e.code == 429:
                if ask == ASKS - 1:
                    raise
                pause = wait_for(e.headers)
                if time.monotonic() >= _hold:
                    print("The server asks for a pause: %d s" % pause, file=sys.stderr, flush=True)
                _hold = max(_hold, time.monotonic() + pause)
                continue
            broken += 1
            if broken == FAULTS:
                raise
        except OSError:                             # no answer in time too
            broken += 1
            if broken == FAULTS:
                raise
        time.sleep(min(60, 5 * 2 ** (broken - 1)))


def picture(path):
    """A BLP file as a picture, or None. Pillow reads the packed kinds; the plain kind (encoding 3, the window frames)
    is read here"""
    with open(path, "rb") as f:
        data = f.read()
    if data[:4] == b"BLP2" and data[8] == 3:
        w, h, at = struct.unpack("<III", data[12:24])
        return Image.frombytes("RGBA", (w, h), data[at:at + w * h * 4], "raw", "BGRA")
    if data[:3] != b"BLP":
        return None
    return Image.open(path).convert("RGBA")


def inside(path, folder):
    path, folder = os.path.realpath(path), os.path.realpath(folder)
    return os.path.commonpath([path, folder]) == folder


# ----- The numbers the test client lays the screens out by -----

def solid_boxes(im, size, most=8):
    """The boxes of a piece of art nothing shows through, in game units from its top left ([x, y, width, height]),
    the largest first: what hides a text under it"""
    w, h = max(1, round(size[0])), max(1, round(size[1]))
    alpha = im.getchannel("A").resize((w, h), Image.BOX)
    left = [[alpha.getpixel((x, y)) >= 200 for x in range(w)] for y in range(h)]
    total, boxes = sum(map(sum, left)), []
    while len(boxes) < most and sum(map(sum, left)) > total * 0.03:
        best, heights = (0,), [0] * w
        for y in range(h):
            heights = [heights[x] + 1 if left[y][x] else 0 for x in range(w)]
            for x in range(w):
                low = heights[x]
                for x2 in range(x, w):
                    low = min(low, heights[x2])
                    if not low:
                        break
                    if low * (x2 - x + 1) > best[0]:
                        best = (low * (x2 - x + 1), x, y - low + 1, x2 - x + 1, low)
        if best[0] < 4:
            break
        _, bx, by, bw, bh = best
        boxes.append([bx, by, bw, bh])
        for y in range(by, by + bh):
            left[y][bx:bx + bw] = [False] * bw
    return boxes


def face_numbers(path):
    """How wide each letter of a font is, and how much closer some pairs stand, in shares of the font's size"""
    from fontTools.ttLib import TTFont      # only here: pip install fonttools
    font = TTFont(path)
    em, cmap, widths = font["head"].unitsPerEm, font.getBestCmap(), font["hmtx"]
    codes = [c for c in list(range(32, 384)) + [0x2013, 0x2014, 0x2018, 0x2019, 0x201c, 0x201d, 0x2022, 0x20ac] if c in cmap]
    of = {}
    for c in codes:
        of.setdefault(cmap[c], []).append(c)
    pairs = {}
    for table in font["kern"].kernTables if "kern" in font else []:
        for (a, b), k in table.kernTable.items():
            for x in of.get(a, ()):
                for y in of.get(b, ()):
                    if k:
                        pairs["%d,%d" % (x, y)] = round(k / em, 4)
    return {"widths": {str(c): round(widths[cmap[c]][0] / em, 4) for c in codes}, "pairs": dict(sorted(pairs.items()))}


def numbers(files):
    atlases = {}
    for name in ATLASES:
        art = files.atlas(name)
        if not art:
            raise SystemExit("The client has no atlas %s" % name)
        im, size = art
        atlases[name] = {"size": size, "solid": solid_boxes(im, size)}
    return {"source": "WoW Forever's own files, read by scripts/true_pictures.py --numbers. Numbers only: widths and "
                      "pairs in shares of the font's size, atlases in game units, solid boxes as [x, y, width, height]",
            "client": files.client, "fonts": {k: list(v) for k, v in FONTS.items()},
            "faces": {k: face_numbers(files.file(v)) for k, v in FACES.items()}, "atlases": atlases}


def write_numbers(files):
    text = json.dumps(numbers(files), indent=1, sort_keys=True)
    text = re.sub(r"\[\s+([^\[\]]*?)\s+\]", lambda m: "[" + re.sub(r"\s+", " ", m.group(1)) + "]", text)   # a box a line
    with open(SIZES, "w", encoding="utf-8") as f:
        f.write(text + "\n")


# ----- Drawing -----

STAND_IN = "interface\\addons\\allset\\"      # AllSet's own pictures: visual_report.py draws them from Media/
BORDER_ORDER = ("LEFT", "RIGHT", "TOP", "BOTTOM", "TOPLEFT", "TOPRIGHT", "BOTTOMLEFT", "BOTTOMRIGHT")


class TrueCanvas(visual_report.Canvas):
    """The screens' canvas (visual_report.py) with the game's fonts and pictures in place of the stand-ins"""

    def __init__(self, nodes, files):
        super().__init__(nodes)
        self.files, self.missing, self.fonts = files, set(), {}

    def art(self, n):
        """A texture node's picture as the game loads it, or None: AllSet's own, a plain colour, none in the client"""
        if n.get("atlas"):
            found = self.files.atlas(n["atlas"])
            if not found:
                self.missing.add(n["atlas"])
            return found and found[0]
        name = str(n.get("tex") or "")
        if not name or name.lower().startswith(STAND_IN) or "white8x8" in name.lower():
            return None
        fdid = int(float(name)) if re.fullmatch(r"\d+(\.0+)?", name) else self.files.file_id(name)
        im = self.files.image(fdid) if fdid else None
        if im is None:
            self.missing.add(name)
        return im

    def tex(self, n):
        im = None if n.get("portrait") else self.art(n)
        if im is None:
            return super().tex(n)
        S, b = visual_report.S, self.box(n["rect"])
        w, h = b[2] - b[0] + 1, b[3] - b[1] + 1
        if w < 1 or h < 1:
            return None
        tile = (n.get("atlas") or "")[:1]
        if n.get("tiled") or tile in ("_", "!"):
            im = tiled(im, w, h, tile, n.get("tiled"), S)
        elif n.get("tc") and not n.get("atlas"):
            im = cut(im, n["tc"])
        elif self.files.margins(n.get("atlas")):
            im = sliced(im, w, h, self.files.margins(n["atlas"]), self.files.atlas(n["atlas"])[1], S)
        im = im.resize((w, h), Image.LANCZOS)
        if n.get("desaturated"):
            im = Image.merge("RGBA", [im.convert("L")] * 3 + [im.getchannel("A")])
        c = n.get("color") or n.get("vertex")
        if c:
            im = Image.merge("RGBA", [x.point(lambda v, k=k: round(v * k)) for x, k in zip(im.split(), c[:3])] + [im.getchannel("A")])
        if n.get("masked"):
            m = Image.new("L", (w * 4, h * 4), 0)
            ImageDraw.Draw(m).ellipse([0, 0, w * 4 - 1, h * 4 - 1], fill=255)
            im.putalpha(ImageChops.multiply(im.getchannel("A"), m.resize((w, h), Image.LANCZOS)))
        a = n.get("alpha", 1) * (n["va"] if n.get("va") is not None else 1)
        if n.get("blend") in ("ADD", "MOD"):
            return self.blend(im, b, a, n["blend"])
        return self.over(im, b, a)

    def blend(self, im, b, a, mode):
        """Laid over with SetBlendMode "ADD" (its light added) or "MOD" (what is below darkened by it, alpha ignored)"""
        under = self.img.crop((b[0], b[1], b[0] + im.width, b[1] + im.height)).convert("RGB")
        light = im.convert("RGB")
        if mode == "ADD":
            light = Image.composite(light, Image.new("RGB", im.size), im.getchannel("A")).point(lambda v: round(v * a))
        self.img.paste((ImageChops.add if mode == "ADD" else ImageChops.multiply)(under, light), (b[0], b[1]))

    def frame(self, n):
        file = str(n.get("edgeFile") or "")
        edge = self.art({"tex": file}) if n.get("backdrop") and file else None
        if edge is None:
            return super().frame(n)
        # a backdrop's border (UI-Tooltip-Border): one picture of eight squares, the edges tiled between the corners
        S, a = visual_report.S, n.get("alpha", 1)
        e, b, bg = round((n.get("edge") or 16) * S), self.box(n["rect"]), n.get("bg") or [1, 1, 1, 1]
        inset = round(e / 4)
        inner = (max(1, b[2] - b[0] + 1 - 2 * inset), max(1, b[3] - b[1] + 1 - 2 * inset))
        ground = self.art({"tex": n.get("bgFile")}) if n.get("bgFile") else None
        if ground is not None:
            ground = tint(tiled(ground, *inner, "", 32, S), bg)
        elif n.get("bgFile"):
            ground = Image.new("RGBA", inner, visual_report.rgb(bg) + (round(255 * float(bg[3])),))
        if ground is not None:
            self.over(ground, (b[0] + inset, b[1] + inset), a)
        side = edge.height
        for i, k in enumerate(BORDER_ORDER):
            part = edge.crop((i * side, 0, (i + 1) * side, side)).resize((e, e), Image.LANCZOS)
            w, h = b[2] - b[0] + 1 - 2 * e, b[3] - b[1] + 1 - 2 * e
            if k in ("TOP", "BOTTOM"):
                part = part.transpose(Image.Transpose.ROTATE_270)
            x = b[2] + 1 - e if "RIGHT" in k else b[0] + (e if k in ("TOP", "BOTTOM") else 0)
            y = b[3] + 1 - e if "BOTTOM" in k else b[1] + (e if k in ("LEFT", "RIGHT") else 0)
            size = (w, e) if k in ("TOP", "BOTTOM") else (e, h) if k in ("LEFT", "RIGHT") else (e, e)
            if size[0] > 0 and size[1] > 0:
                whole = Image.new("RGBA", size)
                for px in range(0, size[0], e):
                    for py in range(0, size[1], e):
                        whole.paste(part, (px, py))
                self.over(tint(whole, n.get("border")), (x, y), a)
        return None

    def tooltip(self, n):
        """The game's tooltip: its ground black at its own alpha, its border 7 units wide (TooltipDefaultLayout)"""
        L, B, R, T = n["rect"]
        c = 7
        self.tex({"atlas": "Tooltip-NineSlice-Center", "rect": [L + 3, B + 3, R - 3, T - 3], "color": [0.09, 0.09, 0.19, 1]})
        for k, r in (("CornerTopLeft", [L, T - c, L + c, T]), ("CornerTopRight", [R - c, T - c, R, T]),
                     ("CornerBottomLeft", [L, B, L + c, B + c]), ("CornerBottomRight", [R - c, B, R, B + c]),
                     ("_EdgeTop", [L + c, T - c, R - c, T]), ("_EdgeBottom", [L + c, B, R - c, B + c]),
                     ("!EdgeLeft", [L, B + c, L + c, T - c]), ("!EdgeRight", [R - c, B + c, R, T - c])):
            tile = k[0] if k[0] in "_!" else ""
            self.tex({"atlas": tile + "Tooltip-NineSlice-" + k.lstrip("_!"), "rect": r})

    def letter(self, d, xy, t, fill, face, size, outline, shadow):
        S, key = visual_report.S, (face, size)
        if key not in self.fonts:
            f = ImageFont.truetype(self.files.file(FACES[face]), round(size * S), layout_engine=ImageFont.Layout.BASIC)
            self.fonts[key] = f, (round(size * S) - f.getbbox("H", anchor="ls")[3] + f.getbbox("H", anchor="ls")[1]) / 2
        f, top = self.fonts[key]
        # capitals in the middle of the line, on a baseline of whole pixels
        x, y = xy[0], round(xy[1] + round(size * S) - top)
        if outline:
            d.text((x, y), t, fill=(0, 0, 0), font=f, anchor="ls", stroke_width=S, stroke_fill=(0, 0, 0))
        elif shadow:
            d.text((x + S, y + S), t, fill=visual_report.rgb(shadow), font=f, anchor="ls")
        d.text((x, y), t, fill=fill, font=f, anchor="ls")

    def inline(self, d, t, x, middle):
        im = self.art({"tex": t[0]})
        if im is None:
            return super().inline(d, t, x, middle)
        S = visual_report.S
        self.scratch.alpha_composite(im.resize((round(t[2] * S), round(t[1] * S)), Image.LANCZOS),
                                     (round(x), round(middle - t[1] * S / 2)))


def sliced(im, w, h, margins, size, S):
    """An atlas with margins, w x h: its corners at their own size, the edges and the middle stretched between them"""
    k = im.width / size[0], im.height / size[1]                 # pixels of the picture to a game unit
    left, top, right, bottom = margins
    xs = [(0, left * k[0], 0, left * S), (left * k[0], im.width - right * k[0], left * S, w - right * S),
          (im.width - right * k[0], im.width, w - right * S, w)]
    ys = [(0, top * k[1], 0, top * S), (top * k[1], im.height - bottom * k[1], top * S, h - bottom * S),
          (im.height - bottom * k[1], im.height, h - bottom * S, h)]
    out = Image.new("RGBA", (w, h))
    for x1, x2, ox1, ox2 in xs:
        for y1, y2, oy1, oy2 in ys:
            if x2 > x1 and y2 > y1 and ox2 > ox1 and oy2 > oy1:
                part = im.crop((round(x1), round(y1), round(x2), round(y2)))
                out.paste(part.resize((round(ox2) - round(ox1), round(oy2) - round(oy1)), Image.LANCZOS), (round(ox1), round(oy1)))
    return out


def cut(im, tc):
    """The part of a picture its texture coordinates name (left, right, top, bottom in shares of it)"""
    l, r, t, b = tc
    box = (round(min(l, r) * im.width), round(min(t, b) * im.height), round(max(l, r) * im.width), round(max(t, b) * im.height))
    if box[2] <= box[0] or box[3] <= box[1]:
        return im
    im = im.crop(box)
    if l > r:
        im = im.transpose(Image.Transpose.FLIP_LEFT_RIGHT)
    return im.transpose(Image.Transpose.FLIP_TOP_BOTTOM) if t > b else im


def tint(im, c):
    """A picture times a colour and its alpha"""
    if not c:
        return im
    ks = list(c[:3]) + [c[3] if len(c) > 3 else 1]
    return Image.merge("RGBA", [x.point(lambda v, k=k: round(v * k)) for x, k in zip(im.split(), ks)])


def tiled(im, w, h, way, size, scale):
    """A picture repeated over w x h pixels: way "_" along it only, "!" down it only, "" both ways, each copy `size`
    game units (an atlas: as wide or tall as it is, by its other side)"""
    if way == "_":
        cw, ch = max(1, round(im.width * h / im.height)), h
    elif way == "!":
        cw, ch = w, max(1, round(im.height * w / im.width))
    else:
        cw = ch = round(size * scale)
    im, out = im.resize((cw, ch), Image.LANCZOS), Image.new("RGBA", (w, h))
    for x in range(0, w, cw):
        for y in range(0, h, ch):
            out.paste(im, (x, y))
    return out


def main(argv=None):
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("names", nargs="*", metavar="screen")
    p.add_argument("--all", action="store_true", help="every screen")
    p.add_argument("--numbers", action="store_true", help="write tests/game_sizes.json again")
    p.add_argument("--client", help="the client's version (default: the one tests/game_sizes.json names)")
    p.add_argument("--screens", default=os.path.join(visual_report.OUT, "screens.json"))
    p.add_argument("--out", default=os.path.join(tempfile.gettempdir(), "allset-true-pictures"))
    p.add_argument("--scale", type=int, default=2)
    a = p.parse_args(argv)
    if os.environ.get("CI") or os.environ.get("GITHUB_ACTIONS"):
        raise SystemExit("true_pictures.py never runs on GitHub: the repository and its workflows are public")
    if inside(a.out, REPO):
        raise SystemExit("True pictures hold the game's art, so they stay out of the public repository: %s" % a.out)
    client = a.client or visual_report.SIZES["client"]
    if a.numbers:
        write_numbers(GameFiles(client))
        return 0
    if not os.path.exists(a.screens):
        raise SystemExit("No screens yet: python tests/run_tests.py screens")
    with open(a.screens, encoding="utf-8") as f:
        screens = {s["id"]: s for s in json.load(f)["screens"]}
    unknown = [n for n in a.names if n not in screens]
    if unknown or not (a.names or a.all):
        print("%sScreens:\n  %s" % ("No screen %s. " % ", ".join(unknown) if unknown else "", "\n  ".join(screens)))
        return 1 if unknown else 0
    files, missing = GameFiles(client), set()
    visual_report.S = a.scale
    os.makedirs(a.out, exist_ok=True)
    for name in screens if a.all else a.names:
        canvas = TrueCanvas(screens[name]["nodes"], files)
        path = os.path.join(a.out, name + ".png")
        canvas.draw(screens[name]["nodes"]).save(path)
        missing |= canvas.missing
        print(path)
    if missing:
        print("No file in the client, drawn as stand-ins: " + ", ".join(sorted(missing)))
    return 0


if __name__ == "__main__":
    sys.exit(main())
