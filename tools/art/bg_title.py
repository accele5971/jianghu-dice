#!/usr/bin/env python3
"""標題畫面主視覺：assets/bg/title.png，180×320。

上方 0–110 為留給標題字的靜空（深靛夜空、稀疏星點）；中段大月與歸雁、層層水墨遠山與烽燧；
下段崖邊師徒剪影遠望山谷中亮燈的歸雁客棧；最下方 260–320 壓暗，供介面放選單按鈕。
"""
import random, math, sys, os
import numpy as np
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from bg_lib import *

W, H = 180, 320


def render():
    rnd = random.Random(2024)
    cv = Canvas(W, H)
    cv.vgrad(0, 236, ["k0", "a0", "a0", "d0", "d1", "d2", "v3", "v4", "g3", "g4"], solid=0.45)
    for i in range(60):
        x, y = rnd.randrange(W), int(rnd.random() ** 1.3 * 150)
        cv.px(x, y, rnd.choice(["k5", "a4", "k4", "a3"]) if y > 30 else rnd.choice(["k4", "a3"]))
    for (x, y) in [(30, 40), (150, 24), (122, 92), (16, 120)]:
        cv.px(x, y, "p4")
        for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            cv.px(x + dx, y + dy, "a4")
    # 大月（左中）＋光暈
    mx, my, r = 54, 132, 17
    R = radial(W, H, mx, my, 1)
    cv.a[(R <= r + 9) & bayer_mask(W, H, 0.25) & (cv.a >= 0)] = ci("d1")
    cv.a[(R <= r + 5) & bayer_mask(W, H, 0.5)] = ci("d2")
    cv.a[R <= r] = ci("p4")
    cv.a[(R <= r) & (radial(W, H, mx - 3, my - 3, 1) > r)] = ci("p3")
    cv.a[(R <= r) & (radial(W, H, mx - 5, my - 5, 1) > r + 1)] = ci("p2")
    for (x, y, rr) in [(60, 126, 3), (48, 138, 2), (62, 140, 2), (46, 124, 1)]:  # 月面陰影
        cv.a[radial(W, H, x, y, 1) <= rr] = ci("p3")
    # 雁陣（橫越月前）
    for (x, y) in [(70, 118), (64, 122), (76, 122), (58, 126), (82, 126), (52, 130), (90, 131)]:
        cv.stamp(x, y, ["k...k", ".k.k.", "..k.."], {"k": "k1"})
    # 遠山三層（越遠越淡），山腳霧帶
    layers = [
        (186, [(20, 166, 40, 30), (70, 158, 36, 44), (130, 162, 40, 36), (176, 170, 26, 30)], ("d2", "d1", "d1")),
        (210, [(10, 188, 36, 30), (60, 182, 30, 40), (110, 192, 30, 30), (160, 176, 36, 40)], ("d1", "d0", "d0")),
        (236, [(30, 204, 50, 40), (140, 200, 50, 50)], ("d0", "k1", "k1")),
    ]
    for li, (base, peaks, (l, m, d)) in enumerate(layers):
        for j, (px, py, wl, wr) in enumerate(peaks):
            mountain(cv, px, py, base, wl, wr, l, m, d, seed=li * 10 + j, jag=2, creases=3, concave=1.35,
                     snow=4 if li == 0 else None, snow_cols=("p3", "d2", "d2"))
        fog = np.zeros((H, W), bool); fog[base - 4:base, :] = True
        fogc = {0: "v3", 1: "d2", 2: "d1"}[li]
        cv.a[fog & bayer_mask(W, H, 0.25) & (cv.a >= 0)] = ci(fogc)
    # 烽燧（第二層右峰頂），頂上一點烽火
    bx, by = 160, 177
    cv.stamp(bx - 4, by - 10, [
        ".m.m.m.m.",
        ".llllmmd.",
        "..lllmd..",
        "..llmmd..",
        "..llmdd..",
        ".lllmmdd.",
        ".llmmmdd.",
        "llllmmddd",
        "lllmmmddd",
        "llllmmddd",
    ], {"l": "d1", "m": "d0", "d": "k1"})
    cv.px(bx - 1, by - 12, "g3"); cv.px(bx, by - 13, "v4"); cv.px(bx, by - 12, "g4"); cv.px(bx + 1, by - 14, "k4")
    # 山谷地面
    cv.rect(0, 236, W, H - 236, "k1")
    valley = [(0, 236), (W - 1, 236), (W - 1, 262), (0, 270)]
    cv.poly(valley, "d0")
    # 客棧（谷中，亮燈）
    ix, iy = 96, 222
    cv.stamp(ix, iy, [
        "........kkkkkkkkkkkkkkk.........",
        "......kkkkkkkkkkkkkkkkkkk.......",
        "....kkkkkkkkkkkkkkkkkkkkkkk.....",
        "..kkkkkkkkkkkkkkkkkkkkkkkkkkk...",
        ".k...ddddddddddddddddddddd...k..",
        ".....dyydddyyddddyyddddyydd.....",
        ".....dyydddyyddddyyddddyydd.....",
        "...kkkkkkkkkkkkkkkkkkkkkkkkkk...",
        ".kkkkkkkkkkkkkkkkkkkkkkkkkkkkkk.",
        "...ddddddddddddddddddddddddd....",
        "...dyyyydddrdddyyyyddrddyyyyd...",
        "...dyyyydddddddyyyyddddyyyyd....",
        "...ddddddddddddoooodddddddddd...",
        "...ddddddddddddoooodddddddddd...",
        ".kkkkkkkkkkkkkkkkkkkkkkkkkkkkk..",
    ], {"k": "k0", "d": "k2", "y": "g3", "r": "v3", "o": "g2"})
    cv.px(ix + 10, iy + 1, "k3"); cv.px(ix + 22, iy + 1, "k3")  # 屋脊雪痕
    cv.hline(ix + 9, ix + 23, iy - 1, "d1")
    # 酒旗竿
    cv.vline(ix + 33, iy - 6, iy + 14, "k0"); cv.stamp(ix + 29, iy - 5, ["vvvv", "vppv", "vppv", "vpp.", "v.v."], {"v": "v1", "p": "d2"})
    # 門口光與小路
    for y in range(iy + 15, 262):
        t = (y - iy - 15) / 25
        x0 = int(ix + 15 - t * 26)
        cv.hline(x0, x0 + 3 + int(t * 3), y, "d1")
    lit = np.zeros((H, W), bool)
    lit[iy + 15:iy + 19, ix + 10:ix + 26] = True
    cv.a[lit & bayer_mask(W, H, 0.5)] = ci("w3")
    # 近景懸崖（左下）與師徒剪影
    cliff = [(0, 250), (40, 246), (70, 250), (92, 258), (100, 270), (110, 282), (W - 1, 290), (W - 1, H - 1), (0, H - 1)]
    cv.poly(cliff, "k0")
    edge = mask_poly(W, H, cliff)
    pad = np.pad(edge, 1)
    top = edge & ~pad[0:H, 1:W + 1]
    cv.a[top & (np.arange(W)[None, :] < 96)] = ci("d1")  # 崖頂受天光
    cv.a[top & (np.arange(W)[None, :] >= 96)] = ci("k2")
    # 崖邊枯樹
    tips = bare_tree(cv, 10, 249, 18, seed=4, trunk=("k0", "k0", "k0"), twig="k0", depth=5, spread=0.9, lean=0.25)
    # 師父（高、披風、背劍）與徒弟（矮）
    cv.stamp(52, 227, [
        "....kk....",
        "...kkkk...",
        "...kkkk.r.",
        "....kk.r..",
        "..kkkkkr..",
        ".kkkkkkk..",
        ".kkkkkkk..",
        "kkkkkkkkk.",
        "kkkkkkkk..",
        ".kkkkkkk..",
        ".kkkkkkkk.",
        "..kkkkkkkk",
        "..kkkkkk.k",
        "..kk..kk..",
        "..kk..kk..",
        "..kk...kk.",
        "..kk...kk.",
        ".kkk...kkk",
    ], {"k": "k0", "r": "k1"})
    cv.stamp(66, 233, [
        "...kk...",
        "..kkkk..",
        "..kkkk..",
        "...kk...",
        ".kkkkkk.",
        "kkkkkkk.",
        "kkkkkkkk",
        ".kkkkkk.",
        ".kkkkk..",
        "..k..k..",
        "..k..k..",
        ".kk..kk.",
    ], {"k": "k0"})
    # 邊光（月在左上：剪影左緣一像素淡光）
    src = cv.a.copy()
    for y in range(225, 246):
        for x in range(48, 76):
            if src[y, x] == ci("k0") and src[y, x - 1] != ci("k0"):
                cv.px(x, y, "d1")
    # 披風與髮帶飄（朱紅點綴）
    cv.px(60, 229, "v2"); cv.px(61, 230, "v2"); cv.px(62, 230, "v1")
    cv.px(71, 235, "v3"); cv.px(72, 236, "v2")
    # 最下方壓暗、留給選單
    m = np.zeros((H, W), bool); m[296:, :] = True
    cv.a[m & bayer_mask(W, H, 0.5) & (cv.a == ci("k0"))] = ci("k1")
    return cv


if __name__ == "__main__":
    render().save("assets/bg/title.png")
