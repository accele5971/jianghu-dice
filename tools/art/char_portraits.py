#!/usr/bin/env python3
"""對話立繪產生器（64×96 半身像）。

用法：python3 tools/art/char_portraits.py [角色 ...] [--preview 目錄]
輸出：assets/portraits/<char>_<expr>.png 與 manifest.json

圖層順序（由後到前）：後髮 → 身體（手臂、軀幹、衣領、腰帶、配件）→ 頸 → 耳 → 臉 →
前髮 → 五官（表情圖層）→ 表情附加物（淚、汗、紅暈、包紮）→ 選擇性描邊。
表情只換「五官」與「附加物」兩層；換裝只換身體層的形狀與材質（ramp）。
"""
import os, sys, json
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from char_lib import *

W, H = 64, 96
OUT = os.path.join(ROOT, "assets/portraits")


def P(pts, dx, dy):
    return [(x + dx, y + dy) for x, y in pts]


# =====================================================================  頭部底稿
# x = 臉（皮膚）。座標以頭框左上 (hx, hy) 為原點；臉朝畫面右側的 3/4 側面。
HEADS = {
    "child": dict(face="""
.......xxxxxxxxx.......
.....xxxxxxxxxxxxx.....
....xxxxxxxxxxxxxxx....
...xxxxxxxxxxxxxxxxx...
..xxxxxxxxxxxxxxxxxxx..
..xxxxxxxxxxxxxxxxxxxx.
.xxxxxxxxxxxxxxxxxxxxx.
.xxxxxxxxxxxxxxxxxxxxx.
.xxxxxxxxxxxxxxxxxxxxx.
.xxxxxxxxxxxxxxxxxxxxx.
.xxxxxxxxxxxxxxxxxxxxx.
.xxxxxxxxxxxxxxxxxxxxx.
.xxxxxxxxxxxxxxxxxxxxx.
.xxxxxxxxxxxxxxxxxxxxx.
.xxxxxxxxxxxxxxxxxxxxx.
.xxxxxxxxxxxxxxxxxxxxx.
..xxxxxxxxxxxxxxxxxxxx.
..xxxxxxxxxxxxxxxxxxx..
...xxxxxxxxxxxxxxxxxx..
...xxxxxxxxxxxxxxxxxx..
....xxxxxxxxxxxxxxxxx..
.....xxxxxxxxxxxxxxx...
......xxxxxxxxxxxxx....
........xxxxxxxxxx.....
..........xxxxxx.......
""", ear="""
.ee
eee
eee
eee
eee
.ee
""", ear_at=(-1, 11), neck=[(9, 19), (15, 19), (15, 30), (9, 30)],
        eyes_at=(3, 9), mouth_at=(9, 15), radius=6),
    "man": dict(face="""
......xxxxxxxxx.......
....xxxxxxxxxxxxx.....
...xxxxxxxxxxxxxxx....
..xxxxxxxxxxxxxxxxx...
..xxxxxxxxxxxxxxxxxx..
.xxxxxxxxxxxxxxxxxxx..
.xxxxxxxxxxxxxxxxxxx..
.xxxxxxxxxxxxxxxxxxxx.
.xxxxxxxxxxxxxxxxxxxx.
.xxxxxxxxxxxxxxxxxxxx.
.xxxxxxxxxxxxxxxxxxxx.
.xxxxxxxxxxxxxxxxxxxx.
.xxxxxxxxxxxxxxxxxxxx.
.xxxxxxxxxxxxxxxxxxxx.
.xxxxxxxxxxxxxxxxxxxx.
..xxxxxxxxxxxxxxxxxxx.
..xxxxxxxxxxxxxxxxxxx.
..xxxxxxxxxxxxxxxxxxx.
...xxxxxxxxxxxxxxxxxx.
...xxxxxxxxxxxxxxxxx..
....xxxxxxxxxxxxxxxxx.
....xxxxxxxxxxxxxxxx..
.....xxxxxxxxxxxxxxx..
......xxxxxxxxxxxxx...
.......xxxxxxxxxxx....
........xxxxxxxxx.....
..........xxxxx.......
""", ear="""
.ee
eee
eee
eee
eee
eee
.e.
""", ear_at=(-1, 11), neck=[(8, 20), (16, 20), (17, 34), (7, 34)],
        eyes_at=(3, 10), mouth_at=(9, 16), radius=6),
    "woman": dict(face="""
......xxxxxxxxx.......
....xxxxxxxxxxxxx.....
...xxxxxxxxxxxxxxx....
..xxxxxxxxxxxxxxxxx...
..xxxxxxxxxxxxxxxxxx..
.xxxxxxxxxxxxxxxxxxx..
.xxxxxxxxxxxxxxxxxxx..
.xxxxxxxxxxxxxxxxxxxx.
.xxxxxxxxxxxxxxxxxxxx.
.xxxxxxxxxxxxxxxxxxxx.
.xxxxxxxxxxxxxxxxxxxx.
.xxxxxxxxxxxxxxxxxxxx.
.xxxxxxxxxxxxxxxxxxxx.
.xxxxxxxxxxxxxxxxxxxx.
.xxxxxxxxxxxxxxxxxxxx.
..xxxxxxxxxxxxxxxxxxx.
..xxxxxxxxxxxxxxxxxx..
...xxxxxxxxxxxxxxxxx..
...xxxxxxxxxxxxxxxxx..
....xxxxxxxxxxxxxxxx..
.....xxxxxxxxxxxxxx...
......xxxxxxxxxxxxx...
.......xxxxxxxxxxx....
.........xxxxxxx......
""", ear="""
.ee
eee
eee
eee
eee
.e.
""", ear_at=(-1, 11), neck=[(8, 18), (15, 18), (15, 30), (8, 30)],
        eyes_at=(3, 10), mouth_at=(9, 15), radius=6),
}

# =====================================================================  五官（表情圖層）
# 字元：k 墨線  w 眼白  h 眼睛高光  i 虹膜暗  j 虹膜亮  b 眉（髮色暗階）
#       n 鼻影  N 鼻深影  m 嘴線  M 嘴深  v 口腔  t 牙  s 皮膚亮  o 皮膚影
#       r 紅暈  q 淚  x 擦除（不改）
def feat_key(iris="leath_d", hair="hair_k", skin="skin"):
    return {"k": ("ink", 0), "K": ("ink", 2), "w": ("white_eye", 3), "h": ("white_eye", 5),
            "i": (iris, 1), "j": (iris, 3), "b": (hair, 1), "B": (hair, 3),
            "n": (skin, 2), "N": (skin, 1), "m": (skin, 1), "M": (skin, 0), "o": (skin, 2),
            "s": (skin, 4), "S": (skin, 3), "v": ("verm", 1), "V": ("verm", 2), "t": ("white_eye", 4),
            "r": ("blush", 3), "R": ("blush", 2), "q": ("azure_l", 4), "Q": ("azure_l", 2)}

# 每組：(眼眉圖, 嘴鼻圖)。眼眉圖 15 欄：近眼 0–4、遠眼 10–14；第 0–2 列眉、3–6 列眼。
CHILD_FACES = {
    "calm": ("""
...............
.bbbb.....bbbb.
...............
.kkkk.....kkkk.
kkhiw.....whikk
.wiiw.....wii..
..jj.......jj..
""", """
.....n
....nN
......
...mm.
......
"""),
    "smile": ("""
...............
.bbbb.....bbbb.
b.............b
...............
.kkkk.....kkkk.
k....k...k....k
.r.r........r.r
""", """
.....n
....nN
..m..m
..mvvm
...mm.
"""),
    "angry": ("""
bb..........bb.
..bb......bb...
....b....b.....
.kkkk.....kkkk.
.khiw.....wihk.
..iiw.....wii..
...............
""", """
.....n
....nN
......
..mmmm
.m...m
"""),
    "sad": ("""
...bb.....bb...
.bb.........bb.
...............
...............
.kkkk.....kkkk.
kwwiw.....wiwwk
..jj.......jj..
""", """
.....n
....nN
......
...mm.
..m..m
"""),
    "surprised": ("""
.bbbb.....bbbb.
...............
.kkkk.....kkkk.
kwhiw.....whiwk
.wiiw.....wiiw.
.wjjw.....wjj..
..ww.......w...
""", """
.....n
....nN
...mm.
..mvvm
...mm.
"""),
    "thinking": ("""
..........bbb..
.bbbb.........b
...............
.kkkk.....kkkk.
kkwhi.....wwhik
.wwii......wii.
...jj.......jj.
""", """
.....n
....nN
......
....mm
...m..
"""),
    "sulk": ("""
...............
...............
.bbbbb...bbbbb.
...............
.kkkk.....kkkk.
khiwk.....hiw.k
.jjrr.....rjj..
""", """
.....n
....nN
......
..mmm.
...s..
"""),
    "hurt": ("""
.b..........b..
..bbb.....bbb..
...............
...............
.kkkk.....kkkk.
.....k...khiwk.
....k.....wjj..
""", """
.....n
....nN
......
..mmmm
..mttm
"""),
}

MAN_FACES = {
    "calm": ("""
...............
.bbbbb...bbbbb.
...............
.kkkkk...kkkkk.
kwhii.....whiik
..jj.......jj..
...............
""", """
.....n
....nN
......
......
...mmm
"""),
    "smile": ("""
...............
.bbbbb...bbbbb.
...............
.kkkkk...kkkkk.
k.hii.....hii.k
.ssss.....ssss.
...............
""", """
.....n
....nN
......
..m...m
...mmm.
"""),
    "angry": ("""
bbb..........bb
...bbb.....bb..
...............
.kkkkk...kkkkk.
.khii.....hiik.
..jj.......jj..
...............
""", """
.....n
....nN
......
...mmm
..m..m
"""),
    "sad": ("""
...bbb...bbb...
.bb.........bb.
...............
...............
.kkkkk...kkkkk.
kwhii.....hiiwk
..jj.......jj..
""", """
.....n
....nN
......
......
..mmm.
"""),
    "surprised": ("""
.bbbbb...bbbbb.
...............
...............
.kkkkk...kkkkk.
kwhiw.....whiwk
.wjjw.....wjjw.
..ww.......ww..
""", """
.....n
....nN
......
...mm.
..mvvm
"""),
    "thinking": ("""
..........bbbb.
.bbbbb.........
...............
.kkkkk...kkkkk.
kwwhi.....wwhik
...jj.......jj.
...............
""", """
.....n
....nN
......
......
...mmm.
"""),
    "drunk": ("""
...............
.bbbbb...bbbbb.
...............
...............
.kkkkk...kkkkk.
..ii.......ii..
.rrr.......rrr.
""", """
.....n
....nN
......
..m...m
...mmm.
"""),
    "draw": ("""
bb............b
..bbb.....bbb..
...............
.kkkkk...kkkkk.
.khii.....hiik.
..ww.......ww..
...............
""", """
.....n
....nN
......
......
..mmmm
"""),
}

WOMAN_FACES = {
    "calm": ("""
...............
..bbbb....bbbb.
...............
kkkkk.....kkkkk
.whik.....whik.
..jj.......jj..
...............
""", """
.....n
....nN
......
...mm.
......
"""),
    "smile": ("""
...............
..bbbb....bbbb.
...............
...............
kkkkk.....kkkkk
.r...........r.
...............
""", """
.....n
....nN
......
..m..m
...mm.
"""),
    "angry": ("""
bb...........bb
..bbb......bb..
...............
kkkkk.....kkkkk
.khik.....khik.
..oo.......oo..
...............
""", """
.....n
....nN
......
..mmmm
..m..m
"""),
    "sad": ("""
...bb.....bb...
.bb.........bb.
...............
...............
kkkkk.....kkkkk
.whi.......hiw.
..j.........j..
""", """
.....n
....nN
......
......
..mmm.
"""),
    "surprised": ("""
..bbbb....bbbb.
...............
kkkkk.....kkkkk
.whiw.....whiw.
.wjjw.....wjj..
...............
...............
""", """
.....n
....nN
......
...mm.
..mvvm
"""),
    "thinking": ("""
...........bbb.
..bbbb.........
...............
kkkkk.....kkkkk
.wwhi.....wwhi.
...jj......jj..
...............
""", """
.....n
....nN
......
....mm
...m..
"""),
}

FACESETS = {"child": CHILD_FACES, "man": MAN_FACES, "woman": WOMAN_FACES}


def draw_head(cv, kind, hx, hy, skin="skin"):
    hd = HEADS[kind]
    face = ascii_mask(hd["face"], "x", W, H, hx, hy)
    neck = poly_mask(W, H, P(hd["neck"], hx, hy))
    cv.shade(neck, skin, part="neck", base=2, radius=3)
    cv.cast(["torso", "collar", "collar_in", "inner"], ["neck"], 0, 1, 1)
    ex, ey = hd["ear_at"]
    cv.shade(ascii_mask(hd["ear"], "e", W, H, hx + ex, hy + ey), skin, part="ear", radius=2)
    cv.shade(face, skin, part="face", radius=hd["radius"], bands=(-0.2, 0.25, 0.62, 0.92))
    cv.cast(["neck"], ["face"], 0, 2, 1)
    # 耳窩
    cv.put(hx + ex + 1, hy + ey + 2, skin, 1, "ear")
    cv.put(hx + ex + 1, hy + ey + 3, skin, 2, "ear")
    return face


def draw_face(cv, kind, hx, hy, expr, key):
    eyes, mouth = FACESETS[kind][expr]
    ex, ey = HEADS[kind]["eyes_at"]
    mx, my = HEADS[kind]["mouth_at"]
    cv.stamp(eyes, hx + ex, hy + ey, key, part="feat")
    cv.stamp(mouth, hx + mx, hy + my, key, part="feat")


def hair_locks(cv, locks, hx, hy, material, part="hair", radius=2.2, bands=(-0.25, 0.3, 0.78, 9)):
    for L in locks:
        cv.shade(poly_mask(W, H, P(L, hx, hy)), material, part=part, radius=radius, bands=bands)


def braid(cv, hair, pts, rope="gamb"):
    """麻花辮：沿 pts 排一串小橢圓，交錯明暗成辮紋；末端草繩＋髮梢。"""
    for i in range(len(pts) - 1):
        (x0, y0), (x1, y1) = pts[i], pts[i + 1]
        for t in (0.0, 0.5):
            x = round(x0 + (x1 - x0) * t); y = round(y0 + (y1 - y0) * t)
            m = ellipse_mask(W, H, (x - 2, y - 2, x + 2, y + 2))
            cv.shade(m, hair, part="braid", radius=1.6, bands=(-0.2, 0.3, 0.75, 0.97))
    x, y = pts[-1]
    cv.shade(rect_mask(W, H, x - 1, y + 2, x + 1, y + 3), rope, part="rope", radius=1)
    tip = poly_mask(W, H, [(x - 2, y + 4), (x + 2, y + 4), (x + 1, y + 7), (x - 1, y + 7)])
    cv.shade(tip, hair, part="braid", radius=1)


def strokes(cv, lines, material, level, part=None, width=1):
    for pts in lines:
        m = line_mask(W, H, pts, width) & cv.opaque()
        cv.fill(m, material, level, part)


# =====================================================================  燕歸（入門）
def yan_gui(gender, expr, skin="skin", hair="hair_kb"):
    cv = Canvas(W, H)
    hx, hy = 19, 18
    # ---- 身體：粗布短打（3/4 側身：近肩寬、遠肩窄）
    cloth = "hemp_d"
    torso = poly_mask(W, H, [(25, 45), (38, 45), (44, 49), (46, 95), (18, 95), (19, 52)])
    armL = poly_mask(W, H, [(21, 48), (15, 50), (12, 55), (10, 95), (19, 95), (21, 62)])
    armR = poly_mask(W, H, [(42, 48), (47, 50), (50, 56), (52, 95), (44, 95), (44, 62)])
    cv.shade(armL, cloth, part="armL", radius=4)
    cv.shade(armR, cloth, part="armR", radius=4)
    cv.shade(torso, cloth, part="torso", radius=7)
    inner = poly_mask(W, H, [(26, 45), (37, 45), (32, 55)])
    cv.shade(inner, "paper", part="inner", base=2, radius=2)
    collar_in = line_mask(W, H, [(25, 45), (31, 56)], 2) & torso
    collar = poly_mask(W, H, [(36, 44), (39, 45), (25, 74), (22, 74)]) & torso
    cv.shade(collar_in, cloth, part="collar_in", base=4, radius=1.2)
    cv.shade(collar, cloth, part="collar", base=4, radius=1.5)
    cv.seam(["collar"], ["torso", "collar_in", "inner"], 2, 1, sides="r")
    cv.seam(["collar"], ["torso"], 1, 1, sides="l")
    # 補丁（遠側手臂）：淺色方布＋墨點縫線
    patch = rect_mask(W, H, 45, 62, 50, 68) & cv.part_mask("armR")
    cv.shade(patch, "hemp", part="patch", base=3, radius=2)
    for x, y in [(45, 62), (47, 62), (49, 62), (45, 65), (45, 68), (47, 68), (49, 68)]:
        cv.put(x, y, "hemp_d", 1, "patch")
    # 衣褶：肘彎、袖口堆褶、衣襟下垂
    strokes(cv, [[(13, 74), (16, 77), (18, 77)], [(12, 86), (15, 88)], [(47, 77), (50, 75)],
                 [(46, 88), (50, 86)], [(38, 56), (41, 70)]], cloth, 1)
    strokes(cv, [[(12, 73), (15, 76)], [(12, 85), (14, 86)], [(37, 57), (40, 69)]], cloth, 4)
    strokes(cv, [[(25, 88), (24, 95)], [(33, 88), (34, 95)], [(41, 88), (42, 94)]], cloth, 2)
    # 腰帶（藤黃，近側打結）
    sash = rect_mask(W, H, 18, 81, 46, 85) & (cv.part_mask("torso", "collar"))
    cv.shade(sash, "gamb", part="sash", base=2, radius=2)
    strokes(cv, [[(18, 83), (46, 83)]], "gamb", 1)
    cv.stamp("""
.kk.
kKKk
.kk.
.k.k
.k..k
.k..k
k...k
""", 20, 80, {"k": ("gamb", 2), "K": ("gamb", 4)}, part="knot")
    cv.seam(["torso", "collar", "collar_in", "inner", "sash", "knot", "patch"], ["armL", "armR"], 2, 1)
    cv.seam(["sash", "knot"], ["torso", "collar"], 1, 1, sides="ud")
    # ---- 女：兩條麻花辮垂在胸前，辮尾草繩紮
    if gender == "f":
        braid(cv, hair, [(hx + 2, hy + 14), (hx + 1, hy + 22), (hx + 0, hy + 30), (hx - 1, hy + 38), (hx - 1, hy + 45)])
        braid(cv, hair, [(hx + 21, hy + 14), (hx + 22, hy + 22), (hx + 23, hy + 30), (hx + 24, hy + 37)])
    # ---- 頭
    draw_head(cv, "child", hx, hy, skin)
    # 玉珮（半隻雁）：細繩掛頸，露在衣領內
    strokes(cv, [[(28, 44), (30, 53)], [(36, 44), (32, 53)]], "leather", 2)
    cv.stamp("""
.gG.
gGGg
.gg.
""", 30, 53, {"g": ("bamboo", 3), "G": ("azure_l", 3)}, part="jade")
    cv.put(30, 54, "azure_l", 5, "jade")
    # ---- 前髮
    cap = ellipse_mask(W, H, (hx - 1, hy - 5, hx + 23, hy + 7))
    sideback = poly_mask(W, H, P([(-1, 2), (5, 2), (4, 13), (1, 15), (-1, 11)], hx, hy))
    cv.shade(cap | sideback, hair, part="hair", radius=5, bands=(-0.25, 0.35, 0.8, 9))
    if gender == "m":
        bun = ellipse_mask(W, H, (hx + 6, hy - 11, hx + 14, hy - 4))
        cv.shade(bun, hair, part="bun", radius=3)
        tuft = poly_mask(W, H, P([(8, -11), (11, -14), (10, -10)], hx, hy))
        cv.shade(tuft, hair, part="bun", radius=1)
        cv.shade(rect_mask(W, H, hx + 6, hy - 5, hx + 14, hy - 4), "gamb", part="rope", radius=1.2)
        cv.put(hx + 15, hy - 5, "gamb", 3, "rope"); cv.put(hx + 16, hy - 4, "gamb", 2, "rope")
        locks = [
            [(-1, 1), (6, -1), (5, 6), (3, 13), (0, 8)],
            [(3, -2), (9, -3), (9, 3), (6, 8)],
            [(7, -3), (13, -3), (12, 4), (10, 7)],
            [(11, -3), (16, -3), (15, 3), (13, 8)],
            [(14, -3), (20, -2), (19, 3), (17, 6)],
            [(18, -1), (23, 1), (23, 9), (21, 11)],
            [(2, -4), (10, -6), (6, -1)],
        ]
    else:
        locks = [
            [(-1, 1), (6, -1), (5, 8), (3, 17), (0, 10)],
            [(4, -2), (11, -3), (10, 3), (7, 8)],
            [(10, -3), (14, -3), (13, 3), (12, 6)],
            [(13, -3), (20, -2), (18, 3), (16, 7)],
            [(18, -1), (23, 1), (23, 12), (21, 15)],
            [(2, -4), (10, -6), (6, -1)],
        ]
    hair_locks(cv, locks, hx, hy, hair)
    cv.sheen(["hair"], (hx - 1, hy - 4, hx + 23, hy + 14), width=2, n=1, step=4)
    cv.cast(["face", "ear"], ["hair", "bun"], 1, 1, 1, floor=2)
    # ---- 五官
    key = feat_key("leath_d", hair, skin)
    draw_face(cv, "child", hx, hy, expr, key)
    if expr == "hurt":
        # 額角包紮布條＋擦傷
        cv.stamp("""
..pppp
.pPPPp
pPPPp.
""", hx + 15, hy + 6, {"p": ("paper", 2), "P": ("paper", 4)}, part="band")
        cv.stamp("v.\n.v\nv.", hx + 4, hy + 17, {"v": ("verm", 3)}, part="feat")
    if expr == "sad":
        cv.put(hx + 4, hy + 16, "azure_l", 4, "feat"); cv.put(hx + 4, hy + 17, "azure_l", 3, "feat")
    if expr == "surprised":
        cv.stamp("q\nq", hx + 21, hy + 3, {"q": ("azure_l", 4)}, part="fx")
    cv.selout(skip_bottom=True)
    return cv


# =====================================================================  成人身體共用
def adult_body(cv, robe, robe_collar, inner="paper", narrow=0, collar_w=3):
    """成人 3/4 側身上身：近側手臂、軀幹、遠側手臂、交領。narrow 用於女性收窄肩。"""
    n = narrow
    torso = poly_mask(W, H, [(26, 41), (40, 41), (48 - n, 46), (49 - n, 95), (17 + n, 95), (17 + n, 48)])
    armL = poly_mask(W, H, [(21, 43), (12 + n, 46), (8 + n, 53), (6 + n, 95), (18 + n, 95), (19 + n, 60)])
    armR = poly_mask(W, H, [(44, 43), (51 - n, 46), (55 - n, 53), (57 - n, 95), (47 - n, 95), (47 - n, 60)])
    cv.shade(armL, robe, part="armL", radius=5)
    cv.shade(armR, robe, part="armR", radius=5)
    cv.shade(torso, robe, part="torso", radius=8)
    cv.shade(poly_mask(W, H, [(27, 41), (39, 41), (33, 52)]), inner, part="inner", base=2, radius=2)
    cin = line_mask(W, H, [(26, 41), (33, 53)], 2) & torso
    col = poly_mask(W, H, [(37, 40), (37 + collar_w, 41), (25 + collar_w // 2, 70), (22, 70)]) & torso
    cv.shade(cin, robe_collar, part="collar_in", radius=1.2)
    cv.shade(col, robe_collar, part="collar", radius=1.5)
    cv.seam(["collar"], ["torso", "collar_in", "inner"], 2, 1, sides="r")
    return torso


def vest(cv, leather="leather", fur="fleece"):
    """羊皮坎肩：兩片前襟，毛邊沿著開口與袖孔。"""
    L = poly_mask(W, H, [(18, 46), (27, 42), (30, 52), (27, 95), (17, 95)])
    R = poly_mask(W, H, [(40, 42), (47, 46), (49, 95), (38, 95), (37, 60)])
    cv.shade(L, leather, part="vestL", radius=4)
    cv.shade(R, leather, part="vestR", radius=4)
    # 毛邊：沿開口與肩線
    fur_m = (line_mask(W, H, [(27, 42), (30, 52), (27, 95)], 3) & L) | \
            (line_mask(W, H, [(40, 42), (37, 60), (38, 95)], 3) & R) | \
            (line_mask(W, H, [(18, 46), (27, 42)], 2) & L) | (line_mask(W, H, [(40, 42), (47, 46)], 2) & R)
    cv.shade(fur_m, fur, part="fur", radius=1.5, base=3)
    # 毛簇：每 3 列在毛邊內側壓一格暗，外側長出一格毛尖
    ys, xs = np.nonzero(fur_m)
    for x, y in zip(xs, ys):
        if y % 3 == 0 and not fur_m[y, min(x + 1, W - 1)]:
            cv.put(x, y, fur, 1)
        if y % 3 == 1 and not fur_m[y, max(x - 1, 0)]:
            cv.put(x - 1, y, fur, 4, "fur")
    cv.seam(["vestL", "vestR", "fur"], ["torso", "collar", "collar_in", "inner"], 2, 1)
    cv.seam(["vestL", "vestR", "fur"], ["armL", "armR"], 2, 1)


def gourd(cv, x, y, part="gourd"):
    """酒葫蘆（左上受光）＋朱紅繫繩。(x, y) 為頂端。"""
    top = ellipse_mask(W, H, (x - 2, y + 1, x + 2, y + 5))
    bot = ellipse_mask(W, H, (x - 4, y + 5, x + 4, y + 14))
    cv.shade(top | bot, "gamb", part=part, radius=3, base=2)
    cv.shade(rect_mask(W, H, x - 1, y - 1, x + 1, y), "leather", part=part, radius=1)
    cv.shade(rect_mask(W, H, x - 2, y + 5, x + 2, y + 5), "verm", part=part, radius=1)
    cv.put(x - 2, y + 8, "gamb", 4, part)


# =====================================================================  沈寒舟（掌櫃便服）
def shen(expr):
    cv = Canvas(W, H)
    hx, hy = 21, 10
    adult_body(cv, "azure_d", "azure")
    vest(cv)
    # 腰帶與葫蘆
    belt = rect_mask(W, H, 15, 88, 51, 91) & cv.part_mask("torso", "vestL", "vestR", "fur", "collar")
    cv.shade(belt, "cloth_kd", part="belt", radius=1.5)
    cv.seam(["belt"], ["torso", "vestL", "vestR", "fur", "collar"], 1, 1, sides="ud")
    gourd(cv, 20, 82)
    cv.seam(["torso", "collar", "collar_in", "inner", "vestL", "vestR", "fur", "belt", "gourd"], ["armL", "armR"], 2, 1)
    # 衣褶（袖）
    strokes(cv, [[(7, 72), (11, 76)], [(6, 86), (10, 88)], [(56, 74), (53, 78)], [(57, 87), (53, 89)]], "azure_d", 1)
    strokes(cv, [[(6, 71), (9, 74)], [(5, 85), (8, 86)]], "azure_d", 4)
    if expr == "draw":
        # 左手握劍：劍身直立於近側，護手與握把在畫面下方
        blade = rect_mask(W, H, 8, 30, 9, 83)
        cv.fill(blade, "steel", 4, "blade")
        cv.fill(rect_mask(W, H, 9, 30, 9, 83), "steel", 2, "blade")
        cv.fill(rect_mask(W, H, 8, 30, 8, 60), "steel", 5, "blade")
        cv.put(8, 29, "steel", 4, "blade"); cv.put(9, 29, "steel", 2, "blade")
        cv.fill(rect_mask(W, H, 5, 84, 12, 85), "brass", 3, "guard")
        cv.fill(rect_mask(W, H, 5, 85, 12, 85), "brass", 1, "guard")
        hand = ellipse_mask(W, H, (5, 86, 13, 93))
        cv.shade(hand, "skin", part="hand", radius=2.5)
        cv.fill(rect_mask(W, H, 7, 94, 10, 95), "cloth_kd", 2, "hilt")
        for yy in (88, 90):
            cv.fill(rect_mask(W, H, 6, yy, 12, yy), "skin", 1, "hand")
    draw_head(cv, "man", hx, hy)
    # ---- 頭髮：往後梳成髻，鬢角灰白，前額垂落兩綹
    cap = ellipse_mask(W, H, (hx - 1, hy - 4, hx + 22, hy + 9))
    hairline = poly_mask(W, H, P([(-1, -12), (23, -12), (22, 6), (17, 4), (12, 5), (7, 4), (3, 6), (3, 12), (-1, 13)], hx, hy))
    cv.shade(cap & hairline, "hair_k", part="hair", radius=5, bands=(-0.25, 0.35, 0.8, 9))
    bun = ellipse_mask(W, H, (hx + 4, hy - 9, hx + 12, hy - 2))
    cv.shade(bun, "hair_k", part="bun", radius=3, bands=(-0.25, 0.35, 0.8, 9))
    strokes(cv, [[(hx + 3, hy - 4), (hx + 13, hy - 8)]], "leather", 4, "pin")
    temple = poly_mask(W, H, P([(0, 3), (3, 5), (3, 12), (2, 14), (0, 12)], hx, hy))
    cv.shade(temple, "hair_g", part="hair", radius=1.5, bands=(-0.25, 0.3, 0.78, 9))
    # 前額垂落一綹（遠側）
    strokes(cv, [[(hx + 14, hy + 4), (hx + 16, hy + 7), (hx + 16, hy + 10)]], "hair_k", 3, "hair")
    strokes(cv, [[(hx + 15, hy + 4), (hx + 17, hy + 7)]], "hair_k", 2, "hair")
    # 灰白髮絲：梳理的線條
    strokes(cv, [[(hx + 3, hy - 1), (hx + 8, hy - 3)], [(hx + 13, hy - 3), (hx + 18, hy - 1)]], "hair_g", 3, "hair")
    cv.sheen(["hair", "bun"], (hx - 1, hy - 4, hx + 22, hy + 14), width=2, n=1, step=3)
    cv.cast(["face", "ear"], ["hair"], 1, 1, 1, floor=2)
    # ---- 五官
    key = feat_key("leath_d", "hair_k", "skin")
    draw_face(cv, "man", hx, hy, expr, key)
    # 法令與顴骨稜線（成人）
    cv.put(hx + 16, hy + 18, "skin", 2, "feat")
    # 短鬚：唇上八字、下巴一撮，灰黑
    bk = {"b": ("hair_g", 1), "B": ("hair_g", 2), "c": ("hair_g", 3)}
    cv.stamp("""
..bBBbb.
.b.....b
""", hx + 9, hy + 18, bk, part="beard")
    cv.stamp("""
...bcb...
..bBcBb..
...bBb...
....b....
""", hx + 7, hy + 23, bk, part="beard")
    if expr == "drunk":
        cv.stamp("rr......rr\n.r.......r", hx + 3, hy + 16, {"r": ("blush", 3)}, part="fx")
        cv.put(hx + 14, hy + 17, "blush", 3, "fx")
    if expr == "sad":
        pass
    cv.selout(skip_bottom=True)
    return cv


# =====================================================================  裴九娘（鑄劍師）
def pei(expr):
    cv = Canvas(W, H)
    hx, hy = 21, 11
    adult_body(cv, "ochre", "leath_d", narrow=2)
    # 粗麻圍裙：胸前一片，頸帶
    apron = poly_mask(W, H, [(24, 56), (42, 56), (45, 95), (21, 95)])
    cv.shade(apron, "hemp", part="apron", radius=5, base=3)
    strokes(cv, [[(25, 56), (28, 41)], [(41, 56), (38, 41)]], "hemp", 2, "strap")
    cv.seam(["apron"], ["torso", "collar", "collar_in", "inner"], 2, 1)
    # 圍裙上的焦痕與補綴
    for x, y in [(29, 70), (30, 70), (39, 79), (40, 79), (26, 88)]:
        cv.put(x, y, "hemp", 1, "apron")
    strokes(cv, [[(33, 60), (33, 95)]], "hemp", 2)
    strokes(cv, [[(34, 60), (34, 95)]], "hemp", 4)
    # 腰帶
    belt = rect_mask(W, H, 17, 82, 49, 84) & cv.part_mask("torso", "apron", "collar")
    cv.shade(belt, "leath_d", part="belt", radius=1.2)
    # 袖口焦痕（捲起的袖口，近側手肘）
    cuff = rect_mask(W, H, 6, 78, 19, 81) & cv.part_mask("armL")
    cv.shade(cuff, "ochre", part="cuff", base=4, radius=1.5)
    for x, y in [(8, 79), (11, 80), (14, 78), (16, 80)]:
        cv.put(x, y, "ink", 2, "cuff")
    fore = poly_mask(W, H, [(9, 82), (17, 82), (17, 95), (9, 95)])
    cv.shade(fore, "skin_mid", part="fore", radius=3)
    cuff2 = rect_mask(W, H, 46, 78, 56, 81) & cv.part_mask("armR")
    cv.shade(cuff2, "ochre", part="cuff", base=4, radius=1.5)
    cv.put(49, 79, "ink", 2, "cuff"); cv.put(53, 80, "ink", 2, "cuff")
    fore2 = poly_mask(W, H, [(48, 82), (54, 82), (55, 95), (48, 95)])
    cv.shade(fore2, "skin_mid", part="fore", radius=3)
    cv.seam(["torso", "apron", "strap", "belt", "collar", "collar_in", "inner"], ["armL", "armR", "cuff", "fore"], 2, 1)
    cv.seam(["cuff"], ["armL", "armR"], 1, 1, sides="u")
    strokes(cv, [[(9, 66), (13, 70)], [(52, 66), (50, 71)]], "ochre", 1)
    draw_head(cv, "woman", hx, hy, "skin_mid")
    # ---- 頭髮：高挽髮髻，赭色頭巾包髮，額前碎髮
    cap = ellipse_mask(W, H, (hx - 1, hy - 4, hx + 22, hy + 9))
    hairline = poly_mask(W, H, P([(-1, -12), (23, -12), (22, 6), (17, 3), (12, 5), (8, 3), (3, 6), (3, 13), (-1, 15)], hx, hy))
    cv.shade(cap & hairline, "hair_k", part="hair", radius=5, bands=(-0.25, 0.35, 0.8, 9))
    scarf = poly_mask(W, H, P([(0, -1), (5, -6), (13, -8), (20, -5), (22, 0), (12, -1), (4, 1)], hx, hy))
    cv.shade(scarf, "verm_d", part="scarf", radius=3)
    bun = ellipse_mask(W, H, (hx + 2, hy - 12, hx + 11, hy - 4))
    cv.shade(bun, "hair_k", part="bun", radius=3, bands=(-0.25, 0.35, 0.8, 9))
    knot = poly_mask(W, H, P([(-2, -3), (1, -4), (-3, 3), (-4, 1)], hx, hy))
    cv.shade(knot, "verm_d", part="scarf", radius=1)
    strokes(cv, [[(hx + 3, hy + 1), (hx + 9, hy - 1)], [(hx + 12, hy - 2), (hx + 19, hy - 1)]], "verm_d", 4, "scarf")
    # 鬢邊垂下兩縷
    hair_locks(cv, [[(0, 4), (4, 5), (3, 14), (1, 20), (0, 13)], [(17, 4), (20, 4), (21, 12), (19, 15)]], hx, hy, "hair_k")
    hair_locks(cv, [[(11, 3), (14, 3), (13, 8), (11, 10)]], hx, hy, "hair_k")
    cv.sheen(["hair", "bun"], (hx - 1, hy - 12, hx + 22, hy + 14), width=2, n=1, step=3)
    cv.cast(["face", "ear"], ["hair", "scarf"], 1, 1, 1, floor=2)
    key = feat_key("leath_d", "hair_k", "skin_mid")
    draw_face(cv, "woman", hx, hy, expr, key)
    # 唇色、炭灰一抹
    cv.put(hx + 14, hy + 20, "verm", 2, "feat")
    cv.put(hx + 5, hy + 19, "skin_mid", 2, "feat"); cv.put(hx + 6, hy + 19, "skin_mid", 2, "feat")
    cv.selout(skip_bottom=True)
    return cv


# =====================================================================  雷震岳（總鏢頭）
def lei(expr):
    cv = Canvas(W, H)
    hx, hy = 21, 10
    adult_body(cv, "leather", "leath_d", narrow=-2, collar_w=4)
    # 鐵甲護肩（遠近兩側）＋皮護胸帶
    for box in [(4, 43, 22, 54), (42, 43, 60, 54)]:
        m = ellipse_mask(W, H, box) & cv.part_mask("armL", "armR", "torso")
        cv.shade(m, "iron", part="pauldron", radius=3)
    strokes(cv, [[(10, 49), (16, 46)], [(47, 46), (54, 49)]], "iron", 5, "pauldron")
    strap = line_mask(W, H, [(44, 46), (22, 90)], 4) & cv.part_mask("torso", "collar", "collar_in", "inner")
    cv.shade(strap, "leath_d", part="strap", radius=1.5)
    for t in (0.25, 0.5, 0.75):
        x = round(44 + (22 - 44) * t); y = round(46 + (90 - 46) * t)
        cv.put(x, y, "brass", 4, "strap"); cv.put(x + 1, y, "brass", 2, "strap")
    belt = rect_mask(W, H, 13, 86, 53, 90) & cv.part_mask("torso", "strap", "collar")
    cv.shade(belt, "leath_d", part="belt", radius=1.5)
    cv.shade(rect_mask(W, H, 30, 86, 35, 90), "brass", part="belt", radius=1.5)
    # 鐵護腕（畫面底部）
    for box in [(5, 84, 18, 95), (46, 84, 59, 95)]:
        m = rect_mask(W, H, *box) & cv.part_mask("armL", "armR")
        cv.shade(m, "iron", part="bracer", radius=2)
        for yy in (87, 91):
            cv.fill(rect_mask(W, H, box[0], yy, box[2], yy) & m, "iron", 1, "bracer")
    cv.seam(["torso", "strap", "belt", "collar", "collar_in", "inner"], ["armL", "armR", "pauldron", "bracer"], 2, 1)
    cv.seam(["pauldron"], ["armL", "armR", "torso"], 2, 1, sides="d")
    draw_head(cv, "man", hx, hy, "skin_mid")
    # ---- 頭髮：短髮往後束，褐色頭帶
    cap = ellipse_mask(W, H, (hx - 2, hy - 5, hx + 22, hy + 9))
    hairline = poly_mask(W, H, P([(-2, -12), (23, -12), (22, 5), (12, 3), (3, 5), (3, 12), (-2, 14)], hx, hy))
    cv.shade(cap & hairline, "hair_k", part="hair", radius=5, bands=(-0.25, 0.35, 0.8, 9))
    band = poly_mask(W, H, P([(-1, 1), (22, 0), (22, 2), (-1, 4)], hx, hy)) & cv.part_mask("hair")
    cv.shade(band, "leath_d", part="band", radius=1.2, base=3)
    tails = poly_mask(W, H, P([(-2, 2), (-5, 8), (-4, 9), (-1, 4)], hx, hy))
    cv.shade(tails, "leath_d", part="band", radius=1)
    temple = poly_mask(W, H, P([(0, 4), (3, 5), (3, 12), (0, 12)], hx, hy))
    cv.shade(temple, "hair_g", part="hair", radius=1.5, bands=(-0.25, 0.3, 0.78, 9))
    cv.sheen(["hair"], (hx - 2, hy - 5, hx + 22, hy + 14), width=2, n=1, step=3)
    cv.cast(["face", "ear"], ["hair", "band"], 1, 1, 1, floor=2)
    key = feat_key("leath_d", "hair_k", "skin_mid")
    draw_face(cv, "man", hx, hy, expr, key)
    # 濃眉加粗
    ex, ey = HEADS["man"]["eyes_at"]
    eyes = FACESETS["man"][expr][0].strip("\n").split("\n")
    for y, row in enumerate(eyes):
        for x, ch in enumerate(row):
            if ch == "b":
                cv.put(hx + ex + x, hy + ey + y - 1, "hair_k", 1, "feat")
    # ---- 虯髯：從鬢角沿下顎包到下巴，捲曲成簇
    beard = poly_mask(W, H, P([(1, 14), (4, 15), (7, 21), (12, 22), (17, 20), (20, 15), (22, 17), (20, 25),
                                (16, 31), (10, 32), (5, 28), (1, 21)], hx, hy))
    mouth_hole = poly_mask(W, H, P([(10, 19), (16, 19), (16, 22), (10, 22)], hx, hy))
    cv.shade(beard & ~mouth_hole, "hair_k", part="beard", radius=3, bands=(-0.25, 0.3, 0.78, 9))
    # 捲毛：小 c 形亮點
    bm = cv.part_mask("beard")
    for y in range(hy + 14, hy + 33):
        for x in range(hx, hx + 23):
            if bm[y, x] and (x * 2 + y * 3) % 7 == 0 and bm[y + 1, x + 1]:
                cv.put(x, y, "hair_k", 4, "beard"); cv.put(x + 1, y, "hair_k", 3, "beard")
                cv.put(x - 1, y + 1, "hair_k", 3, "beard")
    cv.stamp("""
.bbbbbbb.
b.......b
""", hx + 9, hy + 18, {"b": ("hair_k", 2)}, part="beard")
    cv.selout(skip_bottom=True)
    return cv


CHARS = {}
for g in ("m", "f"):
    CHARS[f"yan_gui_{g}"] = (lambda e, g=g: yan_gui(g, e),
                             ["calm", "smile", "angry", "sad", "surprised", "thinking", "sulk", "hurt"])


CHARS["shen_hanzhou"] = (shen, ["calm", "smile", "angry", "sad", "surprised", "thinking", "drunk", "draw"])

CHARS["pei_jiuniang"] = (pei, ["calm", "smile", "angry", "sad", "surprised", "thinking"])
CHARS["lei_zhenyue"] = (lei, ["calm", "smile", "angry", "sad", "surprised", "thinking"])


def main(argv):
    prev = None
    if "--preview" in argv:
        prev = argv[argv.index("--preview") + 1]
        argv = [a for a in argv if a not in ("--preview", prev)]
    names = argv or list(CHARS)
    os.makedirs(OUT, exist_ok=True)
    for name in names:
        fn, exprs = CHARS[name]
        imgs = []
        for e in exprs:
            cv = fn(e)
            cv.save(os.path.join(OUT, f"{name}_{e}.png"))
            imgs.append(cv.rgba())
        if prev:
            preview(imgs, os.path.join(prev, f"pt_{name}.png"), 4, cols=4)
    write_manifest()


def write_manifest():
    files = sorted(f for f in os.listdir(OUT) if f.endswith(".png"))
    chars = {}
    for name, (_, exprs) in CHARS.items():
        have = [e for e in exprs if f"{name}_{e}.png" in files]
        if have:
            chars[name] = have
    man = {"size": [W, H], "anchor": "bottom_center", "facing": "right",
           "note": "64×96 半身像，3/4 側面朝畫面右；底邊為裁切邊（無描邊）。檔名 <char>_<expr>.png。",
           "characters": chars, "files": files}
    json.dump(man, open(os.path.join(OUT, "manifest.json"), "w"), ensure_ascii=False, indent=1)


if __name__ == "__main__":
    main(sys.argv[1:])
