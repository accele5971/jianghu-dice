#!/usr/bin/env python3
"""過招場景：assets/bg/duel_<terrain>.png，180×100。

構圖約定：地平線約在 y=54–58；y≥66（下方三分之一）是低對比的地面，供角色站立（腳底約 y=80，
對手可站得較遠、較高）。遠景細節集中在上半部與左右兩側，畫面中央地面保持乾淨。光源左上。
"""
import random, math, sys, os
import numpy as np
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from bg_lib import *

W, H = 180, 100
TERRAINS = ["desert", "river", "town", "mountain_road", "ruins", "canyon", "inn"]


def ground_plane(cv, y0, base, mid, dark, rnd, dash=None, stones=True, edge=None):
    """地面：基色＋依透視遞增間距的橫向紋理；最下方以抖色略壓暗，畫面中央保持乾淨。"""
    cv.rect(0, y0, W, H - y0, base)
    if edge:
        cv.hline(0, W - 1, y0, edge)
    ys = []
    y = y0 + 2
    gap = 2
    while y < H:
        ys.append(y)
        y += gap
        gap += 1
    for k, y in enumerate(ys):
        n = 5 + k
        for i in range(n):
            x = rnd.randrange(W)
            L = 2 + k + rnd.randint(0, 3)
            if 56 < x < 124 and y > 66 and rnd.random() < 0.6:
                continue
            cv.hline(x, min(W - 1, x + L), y, dash or mid)
    m = np.zeros((H, W), bool); m[H - 8:, :] = True
    m &= cv.a == ci(base)
    cv.a[m & bayer_mask(W, H, 0.25)] = ci(mid)
    m = np.zeros((H, W), bool); m[H - 3:, :] = True
    m &= cv.a == ci(base)
    cv.a[m & bayer_mask(W, H, 0.5)] = ci(mid)
    if stones:
        for (x, y) in [(rnd.randint(4, 40), rnd.randint(y0 + 4, H - 6)), (rnd.randint(140, 172), rnd.randint(y0 + 6, H - 5))]:
            cv.stamp(x, y, [".lm.", "lmmd", "mmdd"], {"l": "k6", "m": "k5", "d": "k3"})
            cv.hline(x, x + 4, y + 3, dark)


def clouds(cv, specs, body="p4", und="a5"):
    for (cx, cy, L) in specs:
        cv.hline(cx - L // 2, cx + L // 2, cy, und)
        cv.hline(cx - L // 2 + 3, cx + L // 2 - 2, cy - 1, body)
        cv.hline(cx - L // 4, cx + L // 3, cy - 2, body)
        cv.hline(cx - L // 4 + 2, cx + 2, cy - 3, body)


# ------------------------------------------------------------------ 沙漠
def desert(rnd):
    cv = Canvas(W, H)
    cv.vgrad(0, 62, ["a3", "a4", "a5", "p3", "p3"])
    cv.ellipse(18, 8, 28, 18, "p4")
    clouds(cv, [(110, 14, 30), (160, 24, 18)], "p4", "p3")
    # 遠丘（淡）
    for (px, py, wl, wr, sd) in [(30, 44, 50, 40, 1), (120, 40, 46, 60, 2), (176, 46, 30, 30, 3)]:
        mountain(cv, px, py, 58, wl, wr, "p3", "p2", "p2", seed=sd, jag=0, creases=0, concave=0.55, drift=1.2)
    # 殘烽燧
    cv.stamp(132, 30, ["m.m.m", "llmmd", "llmdd", "lllmd", "llmmd", "lmmdd", "lllmdd"], {"l": "p2", "m": "p1", "d": "p0"})
    # 近沙丘：受光坡亮、背光坡暗，稜線清楚（沙丘稜線呈弧形）
    for (cx, top, w_l, w_r, base) in [(36, 44, 48, 30, 61), (150, 47, 38, 44, 61), (96, 52, 30, 26, 61)]:
        D = Canvas(W, H)
        crest = []
        for x in range(cx - w_l, cx + w_r + 1):
            if x <= cx:
                t = (x - (cx - w_l)) / w_l
                y = base - (base - top) * (t ** 1.6)
            else:
                t = (x - cx) / w_r
                y = top + (base - top) * (t ** 0.7)
            crest.append((x, int(round(y))))
        for (x, y) in crest:
            if 0 <= x < W:
                D.vline(x, y, base, "p3" if x <= cx else "p1")
        # 背光坡上一道弧形稜線陰影
        for (x, y) in crest:
            if cx < x < cx + w_r * 0.5 and 0 <= x < W:
                D.px(x, y + 1, "p0")
        for (x, y) in crest:
            if 0 <= x < W and x <= cx:
                D.px(x, y, "p4")
        cv.paste(D)
    # 稜線上的沙紋
    for (x, y) in [(18, 54), (26, 52), (132, 56), (140, 54)]:
        cv.hline(x, x + 3, y, "p2")
    ground_plane(cv, 60, "p2", "p1", "p0", rnd, edge="p3")
    # 風紋（左右側）
    for (x, y) in [(8, 70), (20, 76), (140, 72), (156, 80), (10, 88), (150, 92)]:
        cv.stamp(x, y, ["..pppp..", "pp....pp"], {"p": "p1"})
    # 枯草叢、駱駝骨
    cv.stamp(6, 60, ["w..w.w", ".w.ww.", "..ww..", "wwwwww"], {"w": "w3"})
    cv.stamp(160, 64, ["pppp..p", "p..pppp", ".p..p.."], {"p": "p4"})
    return cv


# ------------------------------------------------------------------ 河灣
def river(rnd):
    cv = Canvas(W, H)
    cv.vgrad(0, 50, ["a3", "a4", "a5", "a5", "p4"])
    clouds(cv, [(50, 12, 34), (140, 20, 26)])
    for (px, py, wl, wr, sd) in [(20, 34, 40, 36, 1), (90, 30, 40, 44, 2), (160, 36, 40, 30, 3)]:
        mountain(cv, px, py, 48, wl, wr, "a4", "a3", "a3", seed=sd, jag=1, creases=1, concave=0.8)
    for (px, py, wl, wr, sd) in [(50, 42, 40, 30, 4), (140, 40, 36, 40, 5)]:
        mountain(cv, px, py, 50, wl, wr, "b3", "b2", "b1", seed=sd, jag=1, creases=2, concave=0.7)
    # 河面
    cv.rect(0, 48, W, 12, "a3")
    cv.rect(0, 48, W, 1, "a5"); cv.hline(0, W - 1, 49, "a4")
    for (x, y, L) in [(10, 51, 8), (40, 53, 12), (80, 50, 6), (100, 55, 14), (130, 52, 9), (160, 57, 10), (60, 57, 7)]:
        cv.hline(x, x + L, y, "a4"); cv.hline(x + 2, x + L - 2, y, "a5") if L > 8 else None
    cv.hline(0, W - 1, 59, "a2")
    # 渡船
    cv.stamp(118, 46, [
        "......k......",
        "......k......",
        "..wwwwwwwww..",
        "lllllllllllll",
        ".mmmmmmmmmmd.",
        "..ddddddddd..",
    ], {"k": "w1", "w": "w2", "l": "w4", "m": "w3", "d": "w2"})
    # 泥灘河岸
    ground_plane(cv, 60, "p1", "p0", "w3", rnd, edge="w4")
    cv.hline(0, W - 1, 61, "p2")
    # 蘆葦（左右）
    for x in list(range(0, 22, 2)) + list(range(158, 180, 2)):
        h = rnd.randint(8, 16)
        cv.vline(x, 64 - h, 64, "b3")
        cv.px(x, 64 - h, "w4"); cv.px(x, 65 - h, "w4")
        cv.px(x + 1, 64 - h // 2, "b4")
    # 木樁碼頭（左）
    for x in (26, 34):
        cv.rect(x, 52, 2, 12, "w2"); cv.vline(x, 52, 63, "w3")
    cv.rect(22, 54, 18, 2, "w4"); cv.hline(22, 39, 55, "w2")
    return cv


# ------------------------------------------------------------------ 城鎮
def town(rnd):
    cv = Canvas(W, H)
    cv.vgrad(0, 60, ["a3", "a4", "a5", "p4", "p4"])
    clouds(cv, [(90, 8, 30)])
    # 後排屋頂剪影
    for (x0, x1, yr, ye) in [(-4, 60, 20, 30), (54, 120, 16, 28), (112, 186, 22, 31)]:
        cols = hip_roof_cols(x0, x1, yr, ye, 8, upturn=3, turn_len=7)
        cols = {x: v for x, v in cols.items() if 0 <= x < W}
        draw_tile_roof(cv, cols, tile=("k5", "k4", "k4"), ridge_cols=("k5", "k4", "k3"), eave_cap="k6", under="k3",
                       ridge_h=1, finials=False)
    # 店面
    for (x0, x1, kind) in [(0, 56, "shop"), (58, 118, "inn"), (120, W, "smith")]:
        cv.rect(x0, 31, x1 - x0, 25, "p2")
        for x in range(x0, x1, 3):
            pass
        cv.rect(x0, 31, x1 - x0, 2, "p0")
        # 柱
        for x in (x0 + 2, x1 - 4):
            cv.rect(x, 33, 2, 23, "w3"); cv.vline(x, 33, 55, "w4")
        # 門窗：鋪板門
        cv.rect(x0 + 8, 38, x1 - x0 - 18, 18, "w2")
        for x in range(x0 + 9, x1 - 10, 4):
            cv.rect(x, 39, 3, 17, "w3"); cv.vline(x, 39, 55, "w4")
        # 簷下布篷
        aw = {"shop": "a3", "inn": "v2", "smith": "k4"}[kind]
        aw2 = {"shop": "a2", "inn": "v1", "smith": "k3"}[kind]
        cv.rect(x0 + 4, 33, x1 - x0 - 8, 4, aw)
        for x in range(x0 + 4, x1 - 4, 4):
            cv.vline(x + 3, 33, 36, aw2)
        cv.hline(x0 + 4, x1 - 5, 33, shade(aw, 1))
        for x in range(x0 + 5, x1 - 4, 4):
            cv.px(x, 37, aw); cv.px(x + 1, 37, aw)
    # 招牌旗（直幅，不寫字）
    for (x, c, d) in [(44, "p3", "p1"), (104, "g3", "g1"), (128, "a4", "a2")]:
        cv.vline(x + 5, 12, 40, "w2")
        cv.rect(x, 14, 5, 16, c); cv.vline(x + 4, 14, 29, d); cv.hline(x, x + 4, 14, "v2")
        cv.px(x + 1, 30, c); cv.px(x + 3, 30, c)
    # 告示牆（左）
    cv.rect(10, 40, 12, 9, "p3"); cv.rect(11, 41, 4, 5, "p4"); cv.rect(16, 42, 5, 6, "p2")
    cv.hline(10, 21, 40, "w2")
    # 石板街
    ground_plane(cv, 56, "k6", "k5", "k4", rnd, stones=False, edge="k5")
    for k, y in enumerate([60, 65, 72, 81, 92]):
        cv.hline(0, W - 1, y, "k5")
        step = 10 + k * 5
        for x in range((k * 7) % step, W, step):
            cv.vline(x, y + 1, min(H - 1, y + 4 + k * 2), "k5")
            cv.px(x + 1, y + 1, "k7")
    # 水井與木桶（右前）
    cv.stamp(160, 58, [
        "..wwwwwwww..",
        ".w........w.",
        ".w........w.",
        "kkkkkkkkkkkk",
        "lllmmmmmmmdd",
        "llmmmmmmmddd",
        "lmlmmmmmdmdd",
        "llmmmmmmmddd",
        ".dddddddddd.",
    ], {"w": "w3", "k": "k3", "l": "k6", "m": "k5", "d": "k4"})
    cv.stamp(6, 60, [".kkkk.", "lmmmmd", "kkkkkk", "lmmmmd", "lmmmmd", "kkkkkk", ".dddd."],
             {"k": "w1", "l": "w4", "m": "w3", "d": "w2"})
    return cv


# ------------------------------------------------------------------ 山路
def mountain_road(rnd):
    cv = Canvas(W, H)
    cv.vgrad(0, 60, ["a2", "a3", "a4", "a5", "a5"])
    clouds(cv, [(130, 10, 30), (40, 22, 20)])
    for (px, py, wl, wr, sd) in [(30, 14, 40, 36, 1), (100, 8, 36, 40, 2), (160, 18, 30, 30, 3)]:
        mountain(cv, px, py, 50, wl, wr, "a5", "a4", "a4", snow=6, snow_cols=("p4", "k7", "a5"), seed=sd, jag=1, creases=2)
    # 霧帶
    m = np.zeros((H, W), bool); m[38:46, :] = True
    cv.a[m & bayer_mask(W, H, 0.25) & (cv.a >= 0)] = ci("p4")
    for (px, py, wl, wr, sd) in [(60, 34, 40, 36, 4), (150, 30, 40, 40, 5)]:
        mountain(cv, px, py, 58, wl, wr, "a4", "a3", "a2", seed=sd, jag=1, creases=3)
    # 松林剪影（中景）
    for x in range(0, W, 7):
        if 40 < x < 120 and rnd.random() < 0.5:
            continue
        h = rnd.randint(8, 14)
        base = 56
        for k in range(h):
            w = (k * 4) // h
            cv.hline(x - w, x + w, base - h + k, "b1" if k % 3 else "b2")
        cv.px(x, base - h - 1, "b1")
    # 左側崖壁（近景）
    cliff = [(0, 10), (14, 18), (20, 34), (26, 50), (30, 64), (0, 70)]
    cv.poly(cliff, "k4")
    m = mask_poly(W, H, cliff)
    yy, xx = np.mgrid[0:H, 0:W]
    cv.a[m & (xx < 8 + (yy - 10) // 4)] = ci("k5")
    for (x, y) in [(4, 24), (10, 36), (16, 48), (6, 52), (20, 58)]:
        cv.hline(x, x + 5, y, "k3"); cv.hline(x + 1, x + 4, y - 1, "k6")
    cv.a[m & (xx > 18 + (yy - 10) // 3)] = ci("k3")
    # 崖上歪松
    cv.line(14, 18, 26, 8, "w2"); cv.line(15, 18, 27, 8, "w1")
    for (x, y, L) in [(18, 12, 10), (24, 6, 12), (12, 8, 8)]:
        cv.hline(x, x + L, y, "b2"); cv.hline(x + 1, x + L - 2, y - 1, "b3"); cv.hline(x + 2, x + L - 1, y + 1, "b1")
    # 山路：土路＋路邊草
    ground_plane(cv, 58, "w4", "w3", "w2", rnd, edge="w3")
    cv.hline(0, W - 1, 58, "b2"); cv.hline(0, W - 1, 59, "b3")
    for x in range(0, W, 3):
        if rnd.random() < 0.5:
            cv.px(x, 57, "b3")
    # 里程石碑（右）
    cv.stamp(164, 52, [".kkk.", "lmmmd", "lmmmd", "lmkmd", "lmmmd", "lmkmd", "lmmmd", "lmmdd", "kkkkk"],
             {"k": "k3", "l": "k6", "m": "k5", "d": "k4"})
    return cv


# ------------------------------------------------------------------ 廢墟（烽燧殘垣，黃昏）
def ruins(rnd):
    cv = Canvas(W, H)
    cv.vgrad(0, 58, ["d0", "d1", "d2", "v3", "v4", "g3"])
    cv.ellipse(140, 38, 154, 52, "g4")
    cv.hline(130, 166, 46, "d2"); cv.hline(126, 150, 49, "d2")
    for (px, py, wl, wr, sd) in [(40, 46, 50, 40, 1), (130, 48, 40, 60, 2)]:
        mountain(cv, px, py, 58, wl, wr, "d1", "d1", "d0", seed=sd, jag=1, creases=0, concave=0.7)
    # 主烽燧（左，崩了一角）
    T = Canvas(W, H)
    T.poly([(14, 58), (20, 14), (42, 14), (48, 58)], "w4")
    T.poly([(31, 14), (42, 14), (48, 58), (36, 58)], "w3")
    for y in range(18, 58, 4):
        T.hline(14, 48, y, "w3")
    T.a[(T.a == ci("w3")) & (np.arange(W)[None, :] > 33)] = ci("w2")
    # 崩角
    T.a[mask_poly(W, H, [(38, 10), (48, 10), (48, 24), (44, 22), (41, 17)])] = -1
    # 女牆
    for x in range(20, 36, 4):
        T.rect(x, 10, 2, 4, "w4")
    T.selout(dark=-1, light=1)
    cv.paste(T)
    cv.rect(26, 40, 4, 6, "w1")  # 箭窗
    # 右側殘牆
    R = Canvas(W, H)
    R.poly([(120, 58), (124, 34), (132, 30), (140, 36), (146, 32), (152, 42), (156, 58)], "w4")
    R.a[(R.a >= 0) & (np.arange(W)[None, :] > 141)] = ci("w3")
    for y in range(36, 58, 4):
        for x in range(118, 158):
            if R.get(x, y) >= 0:
                R.px(x, y, "w3" if x < 142 else "w2")
    R.selout(dark=-1, light=1)
    cv.paste(R)
    ground_plane(cv, 58, "w4", "w3", "w2", rnd, stones=False, edge="w5")
    # 碎磚、斷矛、殘旗
    for (x, y) in [(8, 64), (54, 62), (150, 66), (166, 74), (30, 86)]:
        cv.stamp(x, y, ["lm.", "lmd", ".dd"], {"l": "w5", "m": "w4", "d": "w2"})
    cv.line(60, 46, 64, 60, "w1")
    cv.stamp(56, 44, ["vvv.", "vvvv", "vv.v", "v..."], {"v": "v2"})
    cv.line(160, 52, 170, 62, "k4"); cv.px(159, 51, "k6")
    return cv


# ------------------------------------------------------------------ 赤崖谷
def canyon(rnd):
    cv = Canvas(W, H)
    cv.vgrad(0, 62, ["g4", "p3", "v4", "v3"])
    # 遠方峽谷壁（逆光、暗紅）
    for (px, py, wl, wr, sd) in [(90, 22, 40, 40, 1)]:
        mountain(cv, px, py, 50, wl, wr, "s1", "s0", "s0", seed=sd, jag=1, creases=2, concave=1.0)
    # 左右兩面赤崖：岩層橫向分段、每層邊緣參差，層間凹縫；左崖背光、右崖受光
    def cliff(edge_fn, x_side, lit):
        cols = (("v3", "v4", "v2", "v1") if lit else ("v1", "v2", "v0", "v0"))
        body, top_hi, crev, deep = cols
        y = 0
        layer = 0
        while y < 64:
            hgt = 3 + (layer * 7) % 6 + (2 if layer % 3 == 0 else 0)
            off = ((layer * 5) % 9) - 4 + (2 if layer % 4 == 1 else 0)
            for yy_ in range(y, min(64, y + hgt)):
                xe = edge_fn(yy_) + off
                xs_ = range(0, max(0, xe)) if x_side == "L" else range(min(W, xe), W)
                for x in xs_:
                    cv.px(x, yy_, body)
                # 邊緣：受光崖左緣亮、背光崖右緣暗一像素
                if x_side == "L":
                    cv.px(xe - 1, yy_, crev)
                else:
                    cv.px(xe, yy_, top_hi)
            # 層頂受光、層底凹縫
            xe = edge_fn(y) + off
            rng_ = range(0, max(0, xe)) if x_side == "L" else range(min(W, xe), W)
            for x in rng_:
                cv.px(x, y, top_hi)
                cv.px(x, min(63, y + hgt - 1), crev)
            # 直向裂隙
            for x in rng_:
                if (x * 7 + layer * 13) % 41 == 0 and hgt > 4:
                    cv.vline(x, y + 1, min(63, y + hgt - 2), crev)
            y += hgt
            layer += 1
    cliff(lambda y: int(40 + 10 * math.sin(y * 0.09) + y * 0.18), "L", False)
    cliff(lambda y: int(134 - 8 * math.sin(y * 0.11 + 1) - y * 0.12), "R", True)
    # 赤焰宮山門（遠，石牌坊剪影）
    cv.stamp(80, 30, [
        "kkkkkkkkkkkkkkkkkkk",
        ".kkkkkkkkkkkkkkkkk.",
        "...k.....k.....k...",
        "..kkkkkkkkkkkkkkk..",
        "...k.....k.....k...",
        "...k.....k.....k...",
        "...k.....k.....k...",
        "...k.....k.....k...",
        "...k.....k.....k...",
    ], {"k": "s0"})
    ground_plane(cv, 60, "s1", "s0", "v1", rnd, stones=False, edge="s2")
    for (x, y) in [(10, 70), (160, 68), (150, 88), (20, 92)]:
        cv.stamp(x, y, [".lm.", "lmmd", "mmdd"], {"l": "s2", "m": "v2", "d": "v1"})
    # 熱氣（地面上方斷續亮點）
    for (x, y) in [(70, 58), (100, 57), (130, 59)]:
        for i in range(0, 12, 3):
            cv.px(x + i, y - (i // 3) % 2, "v4")
    return cv


# ------------------------------------------------------------------ 客棧後院（夜）
def inn(rnd):
    cv = Canvas(W, H)
    cv.vgrad(0, 30, ["k0", "a0", "d0"])
    for i in range(18):
        cv.px(rnd.randrange(W), rnd.randrange(0, 22), rnd.choice(["k5", "a4", "k6"]))
    # 客棧後牆（夯土）＋二樓欄杆
    cols = hip_roof_cols(-10, 190, 6, 18, 10, upturn=2, turn_len=6)
    cols = {x: v for x, v in cols.items() if 0 <= x < W}
    draw_tile_roof(cv, cols, ridge_h=1, finials=False)
    cv.rect(0, 19, W, 37, "p2")
    for y in range(24, 56, 5):
        cv.hline(0, W - 1, y, "p1")
    cv.rect(0, 19, W, 2, "p0")
    for x in (0, 58, 120, 178):
        cv.rect(x, 19, 2, 37, "w3"); cv.vline(x, 19, 55, "w4")
    # 後門與窗
    cv.rect(76, 28, 22, 28, "w2")
    for x in range(77, 98, 4):
        cv.rect(x, 29, 3, 27, "w3"); cv.vline(x, 29, 55, "w4")
    for (wx) in (18, 132):
        cv.rect(wx, 28, 24, 12, "w3"); cv.rect(wx + 1, 29, 22, 10, "p3")
        for x in range(wx + 2, wx + 24, 3):
            cv.vline(x, 29, 38, "w2")
    # 柴堆、酒罈、水缸
    for (x, y) in [(4, 46), (11, 46), (7, 41)]:
        cv.stamp(x, y, [".kkk.", "vvvvv", "lmmmd", "lmmdd", "lmmdd", ".mdd."], {"k": "k3", "v": "v2", "l": "w5", "m": "w4", "d": "w3"})
    cv.stamp(150, 40, [".kkkkkkk.", "lllmmmmdd", "llmmmmmdd", "lmmmmmddd", "lmmmmmddd", "lmmmmmddd", ".mmmmmdd.", "..ddddd.."],
             {"k": "k2", "l": "k6", "m": "k5", "d": "k4"})
    # 院子地面：夯土＋青石
    ground_plane(cv, 56, "p1", "p0", "w3", rnd, stones=False, edge="p0")
    for k, y in enumerate([62, 70, 82]):
        cv.hline(0, 40, y, "p0"); cv.hline(140, W - 1, y, "p0")
    day = cv.copy()
    L = light_field(W, H, [(48, 30, 20, 18, 1.0), (128, 30, 20, 18, 1.0)])
    apply_light(cv, day, L, LUT_NIGHT, zones=((0.4, LUT_LAMP), (0.15, LUT_LAMP_DIM)), spread=0.04)
    # 燈籠與窗光（發光體）
    for (lx, ly) in [(46, 22), (126, 22)]:
        cv.vline(lx + 2, 19, ly - 1, "k2")
        cv.stamp(lx, ly, [".ttt.", "hrrmd", "hrmmd", "rrmmd", "hrmmd", ".mmd.", ".ttt.", "..f.."],
                 {"t": "k2", "r": "g3", "m": "v4", "d": "v3", "h": "g4", "f": "g3"})
    for wx in (18, 132):
        for y in range(29, 39):
            for x in range(wx + 1, wx + 23):
                cv.px(x, y, "w1" if (x - wx - 2) % 3 == 0 else ("g4" if y < 33 else "g3"))
        cv.hline(wx + 1, wx + 22, 34, "w1")
        # 窗光落在地上
        for y in range(57, 63):
            for x in range(wx - 2 + (y - 57), wx + 26 - (y - 57)):
                if (x + y) % 2 == 0 or y < 60:
                    c = cv.get(x, y)
                    if c >= 0:
                        cv.px(x, y, NAMES[shade(c, 1)] if y < 60 else NAMES[c])
    return cv


def main():
    for t in TERRAINS:
        cv = globals()[t](random.Random(TERRAINS.index(t) + 100))
        cv.save(f"assets/bg/duel_{t}.png")


if __name__ == "__main__":
    main()
