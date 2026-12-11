#!/usr/bin/env python3
"""事件插圖：assets/cg/<knot>.png，180×140。

act1_ch06「鏢隊過境」：春日黃昏，震遠鏢局的鏢隊沿官道自右而來，停在歸雁客棧門前。
左側客棧門面（燈籠已點），中右兩輛鏢車、騾馬、鏢師與高挑的鏢旗。人物只畫遠景小人（非角色立繪）。
"""
import random, math, sys, os
import numpy as np
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from bg_lib import *

W, H = 180, 140

HORSE = [
    "...ln...................",
    "..lmmn..................",
    ".lmmmmn.................",
    "lmmmmmnn................",
    "lmd.mmmnn...............",
    ".d...mmmmlllllllllll....",
    ".....mmmmmmmmmmmmmmmm...",
    ".....mmmmmmmmmmmmmmmmmn.",
    "......mmmmmmmmmmmmmmmd.n",
    "......ddmmdddddddmmddd.n",
    "......d.md......dm.d....",
    "......d.md......dm.d....",
    "......d..d......d..d....",
    ".....hh.hh.....hh.hh....",
]
HORSE_KEY = {"l": "w4", "m": "w3", "d": "w2", "n": "w1", "h": "k2"}

WALKER = [
    ".kkk...",
    "kkkkk..",
    ".sss...",
    ".ssd...",
    "..s....",
    ".bbbb..",
    "lbbbbd.",
    "lbbbbd.",
    ".bbbb..",
    ".vvvv..",
    ".bb.b..",
    ".b..d..",
    ".d..d..",
    "kk..kk.",
]


def walker(cv, x, y, body=("a3", "a2", "a1"), sash="v2", flip=False):
    b, l, d = body[1], body[0], body[2]
    cv.stamp(x, y, WALKER, {"k": "k2", "s": "s3", "d": "s1" if False else d, "b": b, "l": l, "v": sash}, flip=flip)
    cv.px(x + (1 if not flip else 5), y + 3, "s2")


def cart(cv, x, y, cover="a2", rnd=None):
    """鏢車：車板＋兩輪＋貨箱蓋油布、繩索；左側車轅。"""
    C = Canvas(W, H)
    C.rect(x, y + 10, 32, 3, "w4"); C.hline(x, x + 31, y + 10, "w5"); C.hline(x, x + 31, y + 12, "w2")
    C.rect(x + 2, y, 28, 10, cover)
    C.hline(x + 2, x + 29, y, NAMES[shade(cover, 2)])
    C.hline(x + 2, x + 29, y + 1, NAMES[shade(cover, 1)])
    C.vline(x + 29, y + 1, y + 9, NAMES[shade(cover, -1)])
    for xx in (x + 9, x + 20):
        C.vline(xx, y, y + 9, "p1")  # 繩
    C.hline(x + 2, x + 29, y + 5, "p1")
    C.line(x, y + 11, x - 14, y + 9, "w3")  # 車轅
    C.line(x, y + 12, x - 14, y + 10, "w2")
    C.selout(dark=-1, light=0)
    cv.paste(C)
    cv.stamp(x + 10, y + 8, [
        "...kkkkk...",
        "..kw.w.wk..",
        ".kw..w..wk.",
        "kw.w.w.w.wk",
        "k.www.www.k",
        "kwwwkkkwwwk",
        "k.www.www.k",
        "kw.w.w.w.wk",
        ".kw..w..wk.",
        "..kw.w.wk..",
        "...kkkkk...",
    ], {"k": "w1", "w": "w4"})


def banner(cv, x, top, base, field="v2", border="g3", length=14, wave=0):
    """鏢旗：竹竿＋三角旗（鋸齒邊），旗往右後飄。"""
    cv.vline(x, top, base, "w4"); cv.vline(x + 1, top, base, "w2")
    cv.px(x, top - 1, "g3")
    for i in range(length):
        h = int((length - i) * 0.7) + 1
        yy = top + 1 + (1 if (i + wave) % 6 in (2, 3, 4) else 0)
        for j in range(h):
            c = field if 0 < j < h - 1 else border
            cv.px(x + 2 + i, yy + j, c)
        if i % 2 == 0:
            cv.px(x + 2 + i, yy + h, border)
    cv.px(x + 4, top + 4, border); cv.px(x + 5, top + 4, border); cv.px(x + 4, top + 5, border)


def render():
    rnd = random.Random(606)
    cv = Canvas(W, H)
    cv.vgrad(0, 100, ["a3", "a4", "a5", "p3", "g4", "g3"], solid=0.45)
    cv.ellipse(150, 70, 164, 84, "p4")
    for (cx, cy, L) in [(120, 22, 40), (60, 36, 26), (160, 48, 20)]:
        cv.hline(cx - L // 2, cx + L // 2, cy, "p3")
        cv.hline(cx - L // 2 + 3, cx + L // 2 - 2, cy - 1, "p4")
        cv.hline(cx - L // 4, cx + L // 3, cy - 2, "p4")
        cv.hline(cx - L // 2 - 2, cx - L // 2 + 6, cy + 1, "g4")
    for (x, y) in [(96, 40), (102, 44), (90, 44), (108, 48)]:
        cv.stamp(x, y, ["k.k", ".k."], {"k": "d1"})
    for (px, py, wl, wr, sd) in [(110, 70, 40, 40, 1), (170, 74, 30, 30, 2), (60, 74, 40, 40, 3)]:
        mountain(cv, px, py, 92, wl, wr, "d2", "d1", "d1", seed=sd, jag=1, creases=1, concave=0.9)
    for (px, py, wl, wr, sd) in [(140, 84, 50, 46, 4)]:
        mountain(cv, px, py, 96, wl, wr, "b3", "b2", "b1", seed=sd, jag=0, creases=2, concave=0.6, drift=0.8)
    cv.stamp(167, 69, [".mm.", "lmmd", "lmmd", "lmdd", "lmmdd"], {"l": "d2", "m": "d1", "d": "d0"})
    # 地面：春草＋官道
    cv.rect(0, 94, W, H - 94, "b3")
    m = np.zeros((H, W), bool); m[132:, :] = True
    cv.dither(m & (cv.a == ci("b3")), "b3", "b2", 0.25)
    road = mask_poly(W, H, [(40, 104), (W - 1, 98), (W - 1, 128), (30, 120)])
    cv.a[road] = ci("p1")
    cv.a[road & bayer_mask(W, H, 0.25) & (np.arange(H)[:, None] > 116)] = ci("p0")
    for x in range(30, W):
        t = (x - 40) / 140
        cv.px(x, int(104 - t * 6), "p2")
        cv.px(x, int(120 + t * 8), "b2")
    for (x, y, L) in [(60, 110, 30), (100, 108, 40), (70, 116, 26), (130, 114, 30)]:  # 車轍
        cv.hline(x, x + L, y, "p0")
    # 客棧門面（左）
    I = Canvas(W, H)
    cols = hip_roof_cols(-20, 56, 30, 44, 14, upturn=4, turn_len=8)
    cols = {x: v for x, v in cols.items() if x >= 0}
    I.rect(0, 45, 50, 64, "p2")
    for y in range(50, 108, 5):
        I.hline(0, 49, y, "p1")
    I.rect(0, 45, 50, 2, "p0")
    I.rect(2, 52, 40, 12, "w4")  # 二樓木構
    for x in range(4, 40, 3):
        I.vline(x, 52, 63, "w3")
    I.rect(2, 60, 42, 4, "w3"); I.hline(2, 43, 60, "w5")
    draw_tile_roof(I, cols, ridge_h=2, finials=False)
    cols2 = hip_roof_cols(-20, 60, 64, 72, 5, upturn=3, turn_len=8)
    draw_tile_roof(I, {x: v for x, v in cols2.items() if x >= 0}, ridge_h=1, finials=False)
    # 門（敞開）
    I.rect(14, 80, 24, 28, "w0"); I.rect(12, 78, 28, 2, "w3"); I.vline(12, 80, 107, "w4"); I.vline(39, 80, 107, "w2")
    I.rect(16, 88, 20, 20, "g1"); I.rect(16, 88, 20, 2, "g0")
    I.rect(16, 80, 20, 6, "a2"); I.vline(26, 80, 85, "a1")
    # 匾
    I.rect(8, 73, 34, 5, "w1"); I.hline(8, 41, 73, "w3"); I.rect(10, 74, 30, 3, "k1")
    for x in range(12, 38, 7):
        I.rect(x, 75, 4, 1, "g2")
    I.rect(0, 107, 52, 3, "k5"); I.hline(0, 51, 107, "k6")
    I.selout(dark=-1, light=0)
    cv.paste(I)
    for lx in (6, 42):
        cv.vline(lx + 2, 72, 74, "k2")
        cv.stamp(lx, 75, [".ttt.", "hrrmd", "hrmmd", "rrmmd", ".mmd.", "..f.."],
                 {"t": "k2", "r": "g3", "m": "v4", "d": "v3", "h": "g4", "f": "g3"})
    # 門口迎客的人（店家，小剪影）
    walker(cv, 22, 94, body=("p3", "p2", "p1"), sash="w2")
    # 鏢隊：前導騎手、兩輛鏢車、步行鏢師
    cv.stamp(50, 88, HORSE, HORSE_KEY)
    cv.stamp(58, 84, [".kkk..", "kkkkk.", ".sss..", ".bbb..", "bbbbbb", ".bvbb.", ".bbbb.", ".b..b.", ".b..b."],
             {"k": "k2", "s": "s3", "b": "a2", "v": "v2"})
    banner(cv, 64, 60, 90, length=13)
    cart(cv, 98, 92)
    cv.stamp(76, 90, HORSE, {"l": "k5", "m": "k4", "d": "k3", "n": "k2", "h": "k1"})
    banner(cv, 112, 56, 92, length=15, wave=2)
    cart(cv, 146, 90, cover="v1")
    cv.stamp(124, 88, HORSE, HORSE_KEY)
    banner(cv, 160, 52, 90, length=14, wave=4)
    walker(cv, 92, 100)
    walker(cv, 134, 99)
    walker(cv, 168, 96)
    walker(cv, 120, 104, body=("k4", "k3", "k2"), sash="g2")
    # 鏢頭（高大、紅披）
    cv.stamp(84, 98, [
        ".kkk...",
        "kkkkk..",
        ".sss...",
        ".ssd...",
        "vvbbbv.",
        "vbbbbbv",
        "vbbbbbv",
        "vbbbbbv",
        ".bggb..",
        ".bb.b..",
        ".b..b..",
        ".b..b..",
        ".d..d..",
        "kk..kk.",
    ], {"k": "k1", "s": "s2", "d": "s1", "b": "k3", "v": "v2", "g": "g3"})
    # 前景草叢
    for x in range(0, W, 2):
        h = rnd.randint(1, 4)
        if 30 < x < 150 and rnd.random() < 0.6:
            continue
        cv.vline(x, H - h, H - 1, "b2" if x % 4 else "b1")
        cv.px(x, H - h - 1, "b4")
    # 夕照：人物與車的左側受光已由描邊處理；整體加一道暖色地平線光
    return cv


if __name__ == "__main__":
    render().save("assets/cg/act1_ch06.png")
