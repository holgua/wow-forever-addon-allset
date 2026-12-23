"""The game's own sizes in the tests (23 Dec 2026, refine/true-pictures/brief.md in the project files): a text as wide as
the game draws it (tests/text_measure.lua, tests/game_sizes.json), what the picture checks count as hidden
(tests/visual.py) and the parts of scripts/true_pictures.py that need no game file.

Run alone: python tests/run_tests.py true_widths   (the harness: tests/harness.py)
"""
import contextlib
import io
import struct
import tempfile

import lupa.lua51 as lupa

from harness import *  # noqa: F401,F403
from harness import GAME_SIZES
import visual
try:
    from PIL import Image
except ImportError:                 # the Release workflow, which draws nothing; the Tests workflow has it
    Image = None


def measure(pixels=None):
    lua = lupa.LuaRuntime(unpack_returned_tuples=True)
    lua.execute(GAME_SIZES)
    lua.globals().PIXELS = pixels
    return lua.globals()


# ---------------------------------------------------------------------------
# How wide a text is
# ---------------------------------------------------------------------------
# AllSet's texts as the game measured them in the self test of 251-alpha (9 Dec 2026), on a screen with 1.862 pixels to a
# unit; the self test rounds each edge, so a width is known to about 1.6 units
MEASURED = [("Improve these", 12, 82.8), ("Right-click: the party panel", 12, 153.1), ("At the last mailbox visit", 12, 134.4),
            ("Click: show the talent trees", 12, 153.1), ("Unread mail", 12, 70.3), ("Healing potions", 14, 109.4),
            ("Hearthstone", 14, 85.9), ("Click: what is in them", 12, 120.3), ("Shift: how it is worked out", 12, 148.4),
            ("Not equipped, counts from level 10", 12, 203.1), ("Dual Wield: not learned", 12, 134.4),
            ("Recently turned in", 12, 104.7)]
g = measure(1.862)
friz, _ = g.FONT_FACE("GameFontNormal")
off = {t: g.TEXT_WIDTH(t, size, friz) - w for t, size, w in MEASURED}
check(all(abs(d) < 2.1 for d in off.values()), "widths: 12 of AllSet's texts as wide as the game measured them, to its rounding",
      off)
check(abs(sum(off.values()) / len(off)) < 0.7, "widths: neither too wide nor too narrow on average", off)
one = measure()
plain, _ = one.FONT_FACE("GameFontNormal")
check(all(one.TEXT_WIDTH(t, z, plain) < g.TEXT_WIDTH(t, z, friz) for t, z, _ in MEASURED),
      "widths: a font drawn as high as whole pixels, rounded up, is a little wider")
g = one
W = lambda t, size=12: g.TEXT_WIDTH(t, size, plain)  # noqa: E731
check(W("WWWW") > 2.5 * W("llll"), "widths: wide letters wider than narrow ones")
check(W("AV") < W("A") + W("V") - 0.5, "widths: a pair of letters set closer (kerning)", (W("AV"), W("A") + W("V")))
check_eq(W("|cffff0000Ready|r"), W("Ready"), "widths: colour codes take no room")
check(abs(W("|TInterface\\Icons\\X:14:20|tReady") - W("Ready") - 20) < 0.01, "widths: an inline picture its own width")
check_eq(W("Ready\nHealing potions"), W("Healing potions"), "widths: the widest of several paragraphs")
check(abs(W("Ready", 24) - 2 * W("Ready")) < 0.01, "widths: twice the size, twice as wide")

# Where it wraps: Cira's name in the quest panel of 285-alpha (96 wide), at half its size a letter one line, in the game two
name = "Cira Moonwhisper"
check(len(name) * 0.5 * 12 <= 96 and g.TEXT_LINES(name, 12, 96, plain) == 2 and g.TEXT_LINES(name, 12, 136, plain) == 1,
      "wraps: a name one line by the old rule and two in the game (285-alpha), one since 286-alpha")
lines = g.TEXT_LINES("One two\nthree four five", 12, W("three four") + 1, plain)
check_eq(lines, 3, "wraps: paragraphs and words")
check(g.WORD_CUT("a Moonwhisper", 12, 40, plain) and not g.WORD_CUT("a Moonwhisper", 12, 100, plain),
      "wraps: a word wider than its box is found")

# Fonts: face, size, shadow
face = lambda f: (g.FACE_NAME(g.FONT_FACE(f)[0]), g.FONT_FACE(f)[1])  # noqa: E731
check_eq([face(f) for f in ("GameFontNormalSmall", "QuestTitleFont", "QuestFontNormalSmall", "NumberFontNormal")],
         [("FRIZQT__", 10), ("MORPHEUS", 18), ("FRIZQT__", 12), ("ARIALN", 14)], "fonts: the game's faces and sizes")
check(g.FONT_EDGE("QuestFont") is None and list(g.FONT_EDGE("GameFontNormal").values()) == [0, 0, 0]
      and g.FONT_EDGE("NumberFontNormal")[1] == "OUTLINE", "fonts: which have a shadow, which an outline")

# ---------------------------------------------------------------------------
# What hides a text (tests/visual.py)
# ---------------------------------------------------------------------------
text = {"t": "text", "name": "W.title", "text": "Party", "rect": [10, 10, 110, 22], "natural": 40, "breaks": [1],
        "justify": "CENTER"}
box = {"t": "tex", "name": "W.border", "color": [0, 0, 0, 1], "rect": [0, 0, 50, 30]}
check_eq(visual.over_texts([text, box]), [("Party", "W.border")], "hidden: a solid box drawn after a text of its window")
check_eq(visual.over_texts([box, text]), [], "hidden: not one drawn before it")
check_eq(visual.over_texts([text, dict(box, rect=[0, 0, 35, 30])]), [], "hidden: beside the letters of a centred text is fine")
check_eq(visual.over_texts([text, dict(box, color=[0, 0, 0, 0.3])]), [], "hidden: a see-through one isn't")
check_eq(visual.over_texts([text, dict(box, name="Other.border")]), [], "hidden: another window may stand in front")
corner = {"t": "tex", "name": "W.corner", "atlas": "UI-Frame-Metal-CornerTopRight", "rect": [20, -70, 115, 25]}
check(visual.over_texts([dict(text, rect=[20, -2, 110, 10], justify="LEFT"), corner]) == [("Party", "W.corner")]
      and visual.over_texts([dict(text, rect=[20, -60, 90, -48], justify="LEFT"), corner]) == [],
      "hidden: under the solid part of the window's border (the names of 256-alpha), not under its empty middle")
tab = lambda y, n: {"t": "tex", "name": "W.Tab%d.Texture1" % n, "atlas": "common-sidetab", "rect": [0, y, 55, y + 60]}  # noqa: E731
check(visual.side_tab_faults([tab(0, 1), tab(52, 2)]) == ["Tab1 over Tab2"] and not visual.side_tab_faults([tab(0, 1), tab(57, 2)]),
      "side tabs: 52 apart their art overlaps (349-alpha), 57 apart it doesn't")

if Image:
    sys.path.insert(0, os.path.join(REPO, "scripts"))
    import true_pictures as tp  # noqa: E402
    import visual_report  # noqa: E402

    # ---------------------------------------------------------------------------
    # The pictures' texts (tests/visual_report.py)
    # ---------------------------------------------------------------------------
    got = visual_report.text_lines("One |cffff0000two|r three", (1, 2, 3), [2, 1])
    check_eq([("".join(t for t, _ in ln)).strip() for ln in got], ["One two", "three"], "pictures: a text broken where the client broke it")
    check(got[0][4][1] == (255, 0, 0) and got[0][0][1] == (1, 2, 3) and got[1][0][1] == (1, 2, 3), "pictures: each letter its colour")
    placed, width = visual_report.place([(t, (0, 0, 0)) for t in "AVA"], "FRIZQT__", 12)
    check(abs(width - W("AVA")) < 0.01 and placed[0][0] == 0 and placed[1][0] < W("A"), "pictures: letters where the client measured them")

    # ---------------------------------------------------------------------------
    # scripts/true_pictures.py, without a game file
    # ---------------------------------------------------------------------------


    def refused(args, **env):
        old = {k: os.environ.pop(k, None) for k in ("CI", "GITHUB_ACTIONS")}
        os.environ.update(env)
        try:
            with contextlib.redirect_stdout(io.StringIO()):
                tp.main(args)
            return ""
        except SystemExit as e:
            return str(e.code)
        finally:
            for k in ("CI", "GITHUB_ACTIONS"):
                os.environ.pop(k, None)
            os.environ.update({k: v for k, v in old.items() if v is not None})


    check("never runs on GitHub" in refused(["party-panel"], CI="true") and "never runs on GitHub" in refused(["--numbers"], GITHUB_ACTIONS="true"),
          "true pictures: refused on GitHub")
    check("stay out of the public repository" in refused(["party-panel", "--out", os.path.join(REPO, "pictures")]),
          "true pictures: refused into the repository")
    try:
        tp.GameFiles("0", os.path.join(REPO, "files"))
        check(False, "true pictures: the game's files never kept in the repository")
    except SystemExit as e:
        check("must stay out of the repository" in str(e) and not os.path.exists(os.path.join(REPO, "files")),
              "true pictures: the game's files never kept in the repository")

    art = Image.new("RGBA", (40, 20), (0, 0, 0, 0))
    art.paste((9, 9, 9, 255), (4, 4, 40, 20))
    check_eq(tp.solid_boxes(art, (20, 10)), [[2, 2, 18, 8]], "true pictures: the box of a piece of art nothing shows through")
    art = Image.new("RGBA", (30, 10), (0, 0, 255, 255))
    art.paste((255, 0, 0, 255), (0, 0, 10, 10))
    art.paste((0, 255, 0, 255), (20, 0, 30, 10))
    out = tp.sliced(art, 100, 10, [10, 0, 10, 0], (30, 10), 1)
    check_eq([out.getpixel((x, 5))[:3] for x in (4, 50, 95)], [(255, 0, 0), (0, 0, 255), (0, 255, 0)],
             "true pictures: a plate with margins keeps its ends, its middle stretched")
    check(out.getpixel((8, 5))[:3] == (255, 0, 0) and out.getpixel((12, 5))[:3] == (0, 0, 255), "true pictures: its ends at their own size")
    out = tp.tiled(art, 60, 10, "_", None, 1)
    check([out.getpixel((x, 5))[:3] for x in (4, 34)] == [(255, 0, 0)] * 2, "true pictures: a border's edge repeated, not stretched")
    check_eq(tp.cut(art, [1, 0.5, 0, 1]).getpixel((2, 5))[:3], (0, 255, 0), "true pictures: a picture cut and mirrored by its coordinates")
    with tempfile.TemporaryDirectory() as tmp:
        blp = os.path.join(tmp, "plain")
        with open(blp, "wb") as f:
            f.write(struct.pack("<4sIBBBBII", b"BLP2", 1, 3, 8, 8, 0, 1, 1) + struct.pack("<16I", 148, *[0] * 15)
                    + struct.pack("<16I", 4, *[0] * 15) + bytes([10, 20, 30, 40]))
        check_eq(tp.picture(blp).getpixel((0, 0)), (30, 20, 10, 40), "true pictures: a plain BLP file read (Pillow can't)")
        open(blp, "wb").close()
        check(tp.picture(blp) is None, "true pictures: a file the client hasn't is none, drawn as a stand-in")
