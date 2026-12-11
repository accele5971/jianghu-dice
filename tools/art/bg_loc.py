#!/usr/bin/env python3
"""地點插圖：assets/bg/loc_<location_id>.png，180×140（id 見 data/map.json）。

每個地點一張，光源左上；遠景用石青／暮色、近景用木／宣紙／竹色階。
第一年近郊五處優先精修，其餘八處為同一套元件組合的完整版本。
"""
import random, math, sys, os
import numpy as np
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from bg_lib import *

W, H = 180, 140


# ------------------------------------------------------------------ 共用元件
def clouds(cv, specs, body="p4", und="a5", hi=None):
    for (cx, cy, L) in specs:
        cv.hline(cx - L // 2, cx + L // 2, cy, und)
        cv.hline(cx - L // 2 + 3, cx + L // 2 - 2, cy - 1, body)
        cv.hline(cx - L // 4, cx + L // 3, cy - 2, body)
        cv.hline(cx - L // 4 + 2, cx + 2, cy - 3, hi or body)


def fog(cv, y0, y1, c, t=0.25, off=(0, 0)):
    m = np.zeros((H, W), bool); m[y0:y1, :] = True
    cv.a[m & bayer_mask(W, H, t, off) & (cv.a >= 0)] = ci(c)


def pine(cv, x, y, h, cols=("b2", "b1", "b0"), trunk="w1"):
    """松：層層三角，左側受光。"""
    lit, mid, dk = cols
    cv.vline(x, y - 2, y, trunk)
    for k in range(h):
        yy = y - 2 - h + k
        w = 1 + (k % 4) + k // 4
        for dx in range(-w, w + 1):
            c = lit if dx < -w // 2 else (dk if dx > w // 2 else mid)
            if k % 4 == 0 and abs(dx) == w:
                continue
            cv.px(x + dx, yy, c)


def tower(cv, x, base, h, w, cols=("p1", "p0", "w3"), crenel=True, broken=0):
    """烽燧／夯土台：梯形，左亮右暗，橫向版築紋。broken = 右上崩角深度。"""
    l, m, d = cols
    T = Canvas(W, H)
    top_w = max(3, int(w * 0.62))
    pts = [(x - w // 2, base), (x - top_w // 2, base - h), (x + top_w // 2, base - h), (x + w // 2, base)]
    T.poly(pts, l)
    msk = T.mask()
    yy, xx = np.mgrid[0:H, 0:W]
    T.a[msk & (xx > x + 1)] = ci(m)
    T.a[msk & (xx > x + w // 4)] = ci(d)
    for y in range(base - h + 4, base, 6):
        for xq in range(x - w // 2, x + w // 2 + 1):
            if T.get(xq, y) >= 0:
                T.px(xq, y, NAMES[shade(T.get(xq, y), -1)])
    if broken:
        T.a[mask_poly(W, H, [(x + 1, base - h - 1), (x + top_w, base - h - 1), (x + top_w, base - h + broken),
                              (x + 3, base - h + broken // 2)])] = -1
    if crenel and not broken:
        for xq in range(x - top_w // 2, x + top_w // 2 + 1, 3):
            T.rect(xq, base - h - 2, 2, 2, l if xq < x else d)
    cv.paste(T)


def house(cv, x0, x1, y_ground, wall_h, roof_h, wall="p2", roof=("k4", "k3", "k2"), door=True, win=True, upturn=2):
    """小屋（正立面）：夯土牆＋筒瓦頂＋門窗。"""
    B = Canvas(W, H)
    B.rect(x0, y_ground - wall_h, x1 - x0, wall_h, wall)
    for y in range(y_ground - wall_h + 3, y_ground, 4):
        B.hline(x0, x1 - 1, y, NAMES[shade(wall, -1)])
    B.hline(x0, x1 - 1, y_ground - wall_h, NAMES[shade(wall, -2)])
    if door:
        cx = (x0 + x1) // 2
        B.rect(cx - 3, y_ground - min(wall_h - 2, 9), 6, min(wall_h - 2, 9), "w1")
        B.vline(cx - 3, y_ground - min(wall_h - 2, 9), y_ground - 1, "w3")
    if win and x1 - x0 > 20:
        for wx in (x0 + 3, x1 - 9):
            B.rect(wx, y_ground - wall_h + 3, 6, 4, "w2")
            B.vline(wx + 2, y_ground - wall_h + 3, y_ground - wall_h + 6, "w1")
    cols = hip_roof_cols(x0 - 3, x1 + 2, y_ground - wall_h - roof_h, y_ground - wall_h, max(2, (x1 - x0) // 4),
                         upturn=upturn, turn_len=5)
    draw_tile_roof(B, cols, tile=roof, ridge_cols=(roof[0], roof[2], roof[2]), ridge_h=1, finials=False,
                   eave_cap=NAMES[shade(roof[0], 1)], under="k1")
    B.selout(dark=-1, light=0)
    cv.paste(B)


def grass_tufts(cv, rnd, y0, y1, cols=("b4", "b3", "b2"), n=40, avoid=None):
    for _ in range(n):
        x, y = rnd.randrange(W), rnd.randrange(y0, y1)
        if avoid and avoid[0] <= x <= avoid[1]:
            continue
        cv.px(x, y, cols[1]); cv.px(x - 1, y - 1, cols[0]); cv.px(x + 1, y, cols[2])


def walker_tiny(cv, x, y, body="a2", hat="k2"):
    cv.stamp(x, y, [".h.", "hhh", ".s.", "bbb", "bbb", "b.b"], {"h": hat, "s": "s3", "b": body})


# ------------------------------------------------------------------ 1 黃沙嶺
def huangsha_ridge(rnd):
    cv = Canvas(W, H)
    cv.vgrad(0, 90, ["a3", "a4", "a5", "p3", "p2"], solid=0.45)
    cv.ellipse(20, 14, 32, 26, "p4")
    # 遠處沙暴：右上一片黃濁
    # 遠處沙暴：右側地平線上一道黃濁（抖色只在大面積漸層）
    yy, xx = np.mgrid[0:H, 0:W]
    dens = np.clip((xx - 96) / 84, 0, 1) * np.clip((yy - 40) / 24, 0, 1) * 0.75
    q = np.floor(dens * 4) / 4          # 量化成 0/25/50/75% 四階，乾淨的抖色帶
    cv.a[(BAYER4[yy % 4, xx % 4] < q * 16) & (yy < 72)] = ci("p2")
    clouds(cv, [(70, 20, 30)], "p4", "a5")
    # 沙丘：三層，越近越大越飽和；每座受光坡亮、背光坡暗，弧形稜線
    def dune(cx, top, wl, wr, base, lit, shd, crest):
        for x in range(cx - wl, cx + wr + 1):
            if not 0 <= x < W:
                continue
            if x <= cx:
                t = (x - (cx - wl)) / wl
                y = base - (base - top) * ((1 - math.cos(t * math.pi)) / 2) ** 0.8
            else:
                t = (x - cx) / wr
                y = top + (base - top) * min(1.0, (t * 1.6) ** 0.9)
            y = int(round(y))
            cv.vline(x, y, H - 1, lit if x <= cx else shd)
            if x <= cx:
                cv.px(x, y, crest)
    cv.rect(0, 70, W, 70, "p2")
    dune(40, 62, 60, 40, 96, "p2", "p1", "p3")
    dune(130, 56, 50, 60, 98, "p2", "p1", "p3")
    # 遠丘上的駱駝商隊剪影
    for i, x in enumerate(range(108, 140, 8)):
        y = 57 + i // 2 + (1 if i == 3 else 0)
        cv.stamp(x, y - 5, ["..k...", ".kk.k.", "kkkkkk", ".k..k.", ".k..k."], {"k": "w2"})
    dune(70, 84, 80, 50, 130, "p3", "p1", "p4")
    dune(170, 92, 40, 30, 130, "p2", "p0", "p3")
    # 背光坡上的風紋
    for (x0, y0) in [(126, 98), (130, 104), (136, 110), (88, 96), (92, 102), (40, 120), (50, 126)]:
        for i in range(8):
            cv.px(x0 + i, y0 + (i // 3), "p0" if x0 > 80 else "p2")
    # 半埋的路標與枯骨
    cv.vline(30, 104, 118, "w2"); cv.vline(31, 104, 118, "w1")
    cv.rect(22, 105, 14, 4, "w4"); cv.hline(22, 35, 105, "w5"); cv.hline(22, 35, 108, "w2")
    cv.px(35, 106, "w4"); cv.px(36, 106, "w4"); cv.px(37, 107, "w4")
    cv.stamp(146, 118, ["pppp...", "p..pppp", ".p.p..p"], {"p": "p4"})
    # 風沙：右往左的細流
    for (x, y, L) in [(120, 80, 20), (60, 92, 26), (140, 112, 24), (10, 98, 16)]:
        for i in range(0, L, 2):
            cv.px(x + i, y + (i // 8), "p4")
    return cv


# ------------------------------------------------------------------ 2 老河灣
def laohe_bend(rnd):
    cv = Canvas(W, H)
    cv.vgrad(0, 80, ["a3", "a4", "a5", "p4"], solid=0.45)
    clouds(cv, [(40, 16, 30), (130, 26, 40)])
    for (px, py, wl, wr, sd) in [(30, 48, 40, 40, 1), (110, 42, 46, 50, 2), (176, 52, 30, 30, 3)]:
        mountain(cv, px, py, 68, wl, wr, "a4", "a3", "a3", seed=sd, jag=1, creases=1, concave=0.9)
    fog(cv, 62, 68, "a5")
    # 對岸綠丘
    for (px, py, wl, wr, sd) in [(150, 60, 50, 40, 4), (40, 64, 50, 40, 5)]:
        mountain(cv, px, py, 74, wl, wr, "b3", "b2", "b1", seed=sd, jag=0, creases=2, concave=0.6, drift=0.8)
    # 大河：從左後彎到右前
    river = mask_poly(W, H, [(0, 72), (W - 1, 72), (W - 1, 92), (120, 96), (90, 110), (70, 140), (0, 140)])
    cv.a[river] = ci("a3")
    yy, xx = np.mgrid[0:H, 0:W]
    cv.a[river & (yy < 78)] = ci("a4")
    cv.a[river & (yy >= 78) & (yy < 84) & bayer_mask(W, H, 0.5)] = ci("a4")
    for (x, y, L) in [(10, 80, 14), (40, 76, 10), (100, 82, 18), (150, 78, 12), (20, 100, 16), (50, 118, 12),
                      (10, 126, 20), (60, 96, 10)]:
        cv.hline(x, x + L, y, "a5"); cv.hline(x + 3, x + L + 4, y + 1, "a4")
    cv.hline(0, W - 1, 72, "a5")
    # 近岸泥灘（右下）
    bank = mask_poly(W, H, [(W - 1, 92), (120, 96), (90, 110), (70, 140), (W - 1, 140)])
    cv.a[bank] = ci("p1")
    edge = bank & ~np.roll(bank, 1, 1)
    cv.a[edge] = ci("p2")
    cv.a[bank & (yy > 124) & bayer_mask(W, H, 0.25)] = ci("p0")
    # 漁村：高腳屋＋曬網
    for (x0, x1, yg) in [(126, 150, 108), (152, 178, 104)]:
        for x in range(x0 + 1, x1, 6):
            cv.vline(x, yg, yg + 6, "w2")
        house(cv, x0, x1, yg, 10, 5, wall="w4", roof=("p1", "p0", "w3"), win=False)
    for x in range(100, 122, 2):
        cv.vline(x, 98, 108 - (x - 100) // 4, "w1")
    for y in range(99, 106):
        for x in range(100, 122):
            if (x + y) % 3 == 0:
                cv.px(x, y, "k4")
    cv.hline(98, 123, 98, "w3")
    # 渡船與艄公
    cv.stamp(36, 92, [
        "...........kk......",
        "..........kssk.....",
        "...........bb......",
        "..........bbbb.....",
        "...wwwwwwwwbbwwww..",
        "lllllllllllllllllll",
        ".mmmmmmmmmmmmmmmmd.",
        "...dddddddddddddd..",
    ], {"k": "k2", "s": "s3", "b": "a2", "w": "w2", "l": "w4", "m": "w3", "d": "w2"})
    cv.line(52, 90, 60, 104, "w1")  # 篙
    cv.hline(32, 58, 100, "a4")
    # 蘆葦
    for x in range(110, 180, 3):
        h = rnd.randint(6, 12)
        y0 = 96 if x > 120 else 100
        cv.vline(x, y0 - h, y0, "b3"); cv.px(x, y0 - h, "w4")
    return cv


# ------------------------------------------------------------------ 3 柳泉鎮
def liuquan_town(rnd):
    cv = Canvas(W, H)
    cv.vgrad(0, 90, ["a3", "a4", "a5", "p4"], solid=0.45)
    clouds(cv, [(100, 14, 40), (30, 26, 24)])
    for (px, py, wl, wr, sd) in [(60, 40, 50, 50, 1), (150, 36, 40, 50, 2)]:
        mountain(cv, px, py, 60, wl, wr, "a4", "a3", "a3", seed=sd, jag=1, creases=1)
    fog(cv, 54, 60, "p4")
    # 街道兩側：後排屋頂與店面（一點透視往中間收）
    house(cv, 0, 40, 92, 22, 8, wall="p2")
    house(cv, 42, 70, 84, 18, 7, wall="p3")
    house(cv, 110, 138, 84, 18, 7, wall="p2")
    house(cv, 140, 180, 92, 22, 8, wall="p3")
    # 書肆布篷與兵器鋪兵器架
    cv.rect(2, 72, 36, 4, "a3")
    for x in range(2, 38, 4):
        cv.vline(x + 3, 72, 75, "a2"); cv.px(x, 76, "a3")
    cv.stamp(6, 78, ["pqpq", "qpqp", "pqpq"], {"p": "p4", "q": "p2"})  # 攤上的書
    cv.rect(142, 72, 36, 4, "k4")
    for x in range(142, 178, 4):
        cv.vline(x + 3, 72, 75, "k3")
    for x in range(150, 174, 4):
        cv.vline(x, 78, 90, "k6"); cv.px(x, 77, "k7")  # 刀槍架
    cv.hline(148, 175, 84, "w2")
    # 武林盟告示牆
    cv.rect(72, 70, 36, 18, "k5"); cv.hline(72, 107, 70, "k6"); cv.vline(107, 70, 87, "k3")
    cols = hip_roof_cols(70, 109, 64, 70, 8, upturn=2, turn_len=4)
    draw_tile_roof(cv, cols, ridge_h=1, finials=False)
    for (x, y, w, h) in [(75, 73, 7, 9), (84, 72, 8, 10), (94, 74, 6, 8), (101, 73, 4, 6)]:
        cv.rect(x, y, w, h, "p3"); cv.vline(x + w - 1, y, y + h - 1, "p1")
        cv.hline(x + 1, x + w - 2, y + 2, "k4"); cv.hline(x + 1, x + w - 3, y + 4, "k5")
    cv.rect(86, 74, 4, 3, "v2")  # 懸賞朱印
    cv.a[(np.arange(H)[:, None] >= 84) & (cv.a < 0)] = ci("p2")
    cv.rect(0, 92, W, H - 92, "p2")
    # 石板街
    street = mask_poly(W, H, [(70, 88), (110, 88), (W - 1, 120), (W - 1, H - 1), (0, H - 1), (0, 120)])
    cv.a[street] = ci("k6")
    for y in [92, 97, 104, 113, 124, 137]:
        for x in range(W):
            if street[y, x]:
                cv.px(x, y, "k5")
    for k, y in enumerate([92, 97, 104, 113, 124]):
        step = 8 + k * 5
        for x in range((k * 5) % step, W, step):
            if street[y + 1, x]:
                cv.vline(x, y + 1, min(H - 1, y + 3 + k * 2), "k5")
    # 泉：石砌泉池（左前）與柳
    cv.ellipse(10, 112, 52, 128, "k5")
    cv.ellipse(13, 114, 49, 125, "a3")
    cv.hline(16, 40, 116, "a5"); cv.hline(22, 46, 120, "a4")
    cv.hline(10, 52, 120, "k4") if False else None
    cv.stamp(26, 104, [".kk.", "kaak", "kaak", ".kk."], {"k": "k4", "a": "a4"})
    cv.vline(28, 108, 114, "a5")
    for (tx, h) in [(160, 60), (62, 40)]:
        tips = bare_tree(cv, tx, 118 if tx > 100 else 92, 26 if tx > 100 else 16, seed=tx, depth=5, spread=0.8)
        for (x, y) in tips:
            for k in range(rnd.randint(6, 14)):
                if (k + x) % 2 == 0 or k < 3:
                    cv.px(x + k // 6, y + k, "b4" if k < 3 else "b3")
    # 行人
    for (x, y, b) in [(84, 96, "a2"), (96, 100, "v2"), (120, 108, "p1"), (60, 110, "k3")]:
        walker_tiny(cv, x, y, b)
    return cv


# ------------------------------------------------------------------ 4 禿鷲寨
def tujiu_fort(rnd):
    cv = Canvas(W, H)
    cv.vgrad(0, 90, ["d0", "d1", "d2", "v3", "g3"], solid=0.4)
    for (px, py, wl, wr, sd) in [(40, 46, 50, 40, 1), (140, 40, 50, 50, 2)]:
        mountain(cv, px, py, 90, wl, wr, "d1", "d0", "d0", seed=sd, jag=2, creases=2)
    fog(cv, 80, 90, "d2")
    cv.rect(0, 90, W, 50, "w2")
    m = np.zeros((H, W), bool); m[90:96, :] = True
    cv.a[m & bayer_mask(W, H, 0.25)] = ci("d0")
    # 寨所在的石崖（右）
    cliff = [(80, 140), (96, 92), (110, 70), (124, 60), (W - 1, 56), (W - 1, 140)]
    cv.poly(cliff, "k3")
    m = mask_poly(W, H, cliff)
    yy, xx = np.mgrid[0:H, 0:W]
    cv.a[m & (xx < 110 + (yy - 60) // 2)] = ci("k4")
    cv.a[m & (xx < 100 + (yy - 60) // 3) & (yy > 90)] = ci("k5")
    for (x, y) in [(112, 80), (130, 76), (150, 90), (104, 104), (140, 110), (120, 124)]:
        cv.hline(x, x + 8, y, "k2"); cv.hline(x + 1, x + 6, y - 1, "k5")
    # 木柵寨牆
    for x in range(120, W, 3):
        top = 44 + ((x * 7) % 5)
        cv.rect(x, top, 2, 16, "w3"); cv.px(x, top, "w5"); cv.vline(x + 1, top, top + 15, "w2")
    cv.hline(118, W - 1, 50, "w1"); cv.hline(118, W - 1, 56, "w1")
    # 望樓
    cv.rect(140, 20, 2, 26, "w2"); cv.rect(156, 20, 2, 26, "w2")
    cv.line(140, 44, 158, 26, "w1"); cv.line(142, 26, 158, 44, "w1")
    cv.rect(136, 16, 26, 6, "w4"); cv.hline(136, 161, 16, "w5"); cv.hline(136, 161, 21, "w2")
    cv.poly([(134, 16), (149, 8), (164, 16)], "w2"); cv.line(134, 16, 149, 8, "w4")
    # 黑旗（禿鷲紋）
    cv.vline(170, 4, 44, "w1")
    cv.stamp(171, 5, ["kkkkkkkk", "kkk.p.kk", "kk.ppp.k", "kkk.p.kk", "kkkkkkk.", "kkkkkk..", "kkkkk...", "kkk....."],
             {"k": "k1", "p": "k6"})
    # 盤旋的禿鷲
    for (x, y) in [(60, 20), (80, 30), (44, 34)]:
        cv.stamp(x, y, ["kk...kk", "..kkk..", "...k..."], {"k": "k1"})
    # 山路
    path = mask_poly(W, H, [(0, 120), (40, 110), (90, 116), (100, 140), (0, 140)])
    cv.a[path] = ci("w3")
    cv.a[path & (yy < 118) & bayer_mask(W, H, 0.5)] = ci("w4")
    for i in range(10):
        x, y = rnd.randint(2, 90), rnd.randint(118, 138)
        cv.stamp(x, y, ["lm", "md"], {"l": "k5", "m": "k4", "d": "k3"})
    # 枯樹與骨堆路標
    bare_tree(cv, 20, 112, 22, seed=13, trunk=("k2", "k1", "k3"), twig="k1", depth=5)
    cv.stamp(60, 104, [".pp.", "pkkp", ".pp.", ".p..", "wwww"], {"p": "p3", "k": "k1", "w": "w2"})
    cv.vline(61, 104, 116, "w2")
    return cv


# ------------------------------------------------------------------ 5 七里烽燧（夜）
def qili_beacon(rnd):
    cv = Canvas(W, H)
    cv.vgrad(0, 100, ["k0", "a0", "a0", "a1", "d1"], solid=0.4)
    for i in range(50):
        x, y = rnd.randrange(W), int(rnd.random() ** 1.5 * 80)
        cv.px(x, y, rnd.choice(["k5", "a4", "k4"]))
    cv.ellipse(20, 10, 34, 24, "p4")
    cv.stamp(20, 10, ["......ppp.....", "....ppppqq....", "..pppppppqq...", "..ppppppppqq..",
                      ".pppppppppqq...", ], {"p": "p4", "q": "p3"})
    cv.a[(radial(W, H, 27, 17, 12, 12) <= 1) & (radial(W, H, 27, 17, 8, 8) > 1) & bayer_mask(W, H, 0.25)] = ci("a1")
    # 長嶺
    ridge_top = [int(92 - 20 * (1 - x / W) ** 1.4 + 3 * math.sin(x * 0.08)) for x in range(W)]
    for x in range(W):
        cv.vline(x, ridge_top[x], H - 1, "a1")
        cv.px(x, ridge_top[x], "a2")
    # 七座烽燧沿嶺遞減
    xs = [24, 62, 92, 116, 136, 152, 166]
    for i, x in enumerate(xs):
        h = max(4, 40 - i * 6)
        w = max(3, 22 - i * 3)
        tower(cv, x, ridge_top[x] + 1, h, w, cols=("a2", "a1", "a0") if i else ("a3", "a2", "a1"), crenel=i > 1,
              broken=8 if i == 0 else (3 if i == 2 else 0))
    # 最近的烽燧上：神秘劍客剪影與劍光
    bx = 24
    top = ridge_top[bx] + 1 - 40
    cv.stamp(bx - 6, top - 8, ["..k..", ".kkk.", "..k..", ".kkk.", "k.k.k", "..k..", ".k.k.", ".k.k."], {"k": "k0"})
    cv.line(bx - 2, top - 5, bx + 10, top - 16, "a5")
    cv.px(bx + 10, top - 16, "p4"); cv.px(bx + 11, top - 17, "p4"); cv.px(bx + 9, top - 17, "a4"); cv.px(bx + 11, top - 15, "a4")
    # 近景：殘垣與散落的箭鏃
    cv.rect(0, 122, W, 18, "a0")
    for x in range(W):
        cv.px(x, 122 + int(2 * math.sin(x * 0.1)), "a1")
    for (x, y) in [(100, 126), (130, 130), (150, 124)]:
        cv.line(x, y, x + 4, y - 6, "k3")
    fog(cv, 108, 122, "a1", 0.25)
    return cv


# ------------------------------------------------------------------ 6 雁門關
def yanmen_pass(rnd):
    cv = Canvas(W, H)
    cv.vgrad(0, 80, ["a2", "a3", "a4", "a5", "k7"], solid=0.4)
    for (px, py, wl, wr, sd) in [(20, 20, 40, 40, 1), (160, 16, 40, 40, 2)]:
        mountain(cv, px, py, 90, wl, wr, "a5", "a4", "a3", snow=10, seed=sd, jag=2, creases=3)
    fog(cv, 72, 84, "p4")
    # 關牆橫跨谷口
    cv.rect(0, 74, W, 16, "k5")
    for x in range(0, W, 4):
        cv.rect(x, 71, 2, 3, "k5")
    for y in range(76, 90, 3):
        cv.hline(0, W - 1, y, "k4")
    cv.hline(0, W - 1, 74, "k6")
    # 關城門樓
    cv.rect(66, 56, 48, 34, "k5"); cv.vline(66, 56, 89, "k6"); cv.vline(113, 56, 89, "k3")
    for y in range(58, 90, 3):
        cv.hline(67, 112, y, "k4")
    cv.ellipse(82, 72, 98, 92, "k1"); cv.rect(82, 82, 17, 8, "k1")
    house(cv, 70, 110, 56, 10, 10, wall="v2", roof=("k4", "k3", "k2"), upturn=4)
    cv.rect(84, 50, 12, 4, "k1"); cv.rect(85, 51, 10, 2, "g2")
    # 雪
    cv.hline(0, W - 1, 70, "p4")
    for x in range(66, 114):
        cv.px(x, 55, "p4")
    # 古戰場：雪地、斷矛、殘碑
    cv.rect(0, 90, W, 50, "p4")
    cv.a[(np.arange(H)[:, None] > 120) & bayer_mask(W, H, 0.25)] = ci("k7")
    road = mask_poly(W, H, [(84, 90), (96, 90), (130, 140), (50, 140)])
    cv.a[road] = ci("k7")
    for (x, y) in [(20, 110), (36, 118), (150, 112), (164, 124), (130, 104)]:
        cv.line(x, y, x - 6, y - 12, "w2"); cv.px(x - 6, y - 12, "k5"); cv.px(x - 7, y - 13, "k6")
    cv.stamp(28, 98, [".kkk.", "kmmmd", "kmlmd", "kmmmd", "kmlmd", "kmmmd", "kkkkk"], {"k": "k3", "m": "k5", "l": "k4", "d": "k4"})
    cv.hline(28, 32, 97, "p4")
    return cv


# ------------------------------------------------------------------ 7 西涼城
def xiliang_city(rnd):
    cv = Canvas(W, H)
    cv.vgrad(0, 70, ["a3", "a4", "a5", "p3", "p2"], solid=0.45)
    clouds(cv, [(60, 12, 40), (150, 22, 30)])
    # 城內屋頂（牆後露出）
    for (x0, x1, yr, ye) in [(10, 50, 34, 42), (40, 90, 30, 40), (110, 150, 32, 42), (140, 180, 36, 44)]:
        cols = hip_roof_cols(x0, x1, yr, ye, 8, upturn=2, turn_len=5)
        draw_tile_roof(cv, cols, tile=("k5", "k4", "k3"), ridge_cols=("k5", "k3", "k3"), ridge_h=1, finials=False)
    # 塔
    tower(cv, 30, 34, 18, 6, cols=("k5", "k4", "k3"), crenel=False)
    # 城牆
    cv.rect(0, 48, W, 40, "p1")
    for y in range(52, 88, 4):
        for x in range(0, W):
            cv.px(x, y, "p0")
    for x in range(0, W, 5):
        cv.rect(x, 44, 3, 4, "p1"); cv.px(x, 44, "p2")
    cv.hline(0, W - 1, 48, "p2")
    # 城門樓（兩層）
    cv.rect(70, 50, 40, 38, "p1"); cv.vline(70, 50, 87, "p2"); cv.vline(109, 50, 87, "p0")
    cv.ellipse(80, 66, 100, 90, "k1"); cv.rect(80, 78, 21, 10, "k1")
    house(cv, 72, 108, 50, 9, 7, wall="v2", upturn=3)
    house(cv, 78, 102, 34, 7, 7, wall="v2", upturn=3)
    # 旗
    for x in (40, 140):
        cv.vline(x, 26, 46, "w2")
        cv.stamp(x + 1, 27, ["ggggg", "gvvvg", "gvvg.", "ggg.."], {"g": "g3", "v": "v2"})
    # 城外：駝隊與商路
    cv.rect(0, 88, W, 52, "p2")
    road = mask_poly(W, H, [(80, 88), (101, 88), (140, 140), (40, 140)])
    cv.a[road] = ci("p1")
    cv.a[road & bayer_mask(W, H, 0.25)] = ci("p0")
    cv.hline(0, W - 1, 88, "p0")
    for (x, y) in [(120, 112), (136, 116), (152, 120)]:
        cv.stamp(x, y, [
            "..kk.......",
            ".kkk...k...",
            "..k...kkk..",
            "..kkkkkkkkk",
            "...kkkkkkk.",
            "...k.k.k.k.",
            "...k.k.k.k.",
        ], {"k": "w3"})
        cv.stamp(x + 6, y - 3, ["vv", "vv"], {"v": "a2"})
    for (x, y, b) in [(52, 104, "a2"), (60, 110, "v2"), (100, 98, "k3")]:
        walker_tiny(cv, x, y, b)
    return cv


# ------------------------------------------------------------------ 8 無名古剎
def nameless_temple(rnd):
    cv = Canvas(W, H)
    cv.vgrad(0, 90, ["a4", "a5", "k7", "p4"], solid=0.4)
    for (px, py, wl, wr, sd) in [(40, 20, 40, 40, 1), (140, 30, 50, 50, 2)]:
        mountain(cv, px, py, 84, wl, wr, "k5", "k4", "k3", seed=sd, jag=2, creases=3, concave=1.4)
    fog(cv, 66, 76, "k7", 0.25)
    fog(cv, 76, 84, "k7", 0.5)
    cv.rect(0, 84, W, 56, "b2")
    for y in range(86, 140, 4):
        for x in range(W):
            if (x * 3 + y) % 7 == 0:
                cv.px(x, y, "b1")
    for (px, py, wl, wr, sd) in [(150, 56, 40, 40, 3)]:
        mountain(cv, px, py, 100, wl, wr, "b2", "b1", "b0", seed=sd, jag=2, creases=2)
    # 古剎：山門＋大殿，屋頂破損
    house(cv, 50, 120, 92, 18, 12, wall="v1", roof=("k4", "k3", "k2"), upturn=4)
    cv.rect(52, 74, 66, 18, "v1")
    for x in (54, 70, 98, 114):
        cv.rect(x, 74, 2, 18, "w2")
    cv.rect(76, 78, 18, 14, "k1")
    cv.rect(80, 68, 10, 4, "k1"); cv.rect(81, 69, 8, 2, "g1")
    cv.rect(66, 64, 6, 3, "k1")  # 破洞
    # 鐘
    cv.stamp(128, 78, ["..ww..", ".gggg.", ".gGgg.", "gggggg", "gGgggg", "gggggd"], {"w": "w2", "g": "g1", "G": "g2", "d": "g0"})
    cv.line(124, 76, 136, 76, "w2"); cv.vline(124, 76, 92, "w2"); cv.vline(136, 76, 92, "w2")
    # 石階
    for i, y in enumerate(range(92, 140, 6)):
        cv.rect(70 - i * 4, y, 30 + i * 8, 6, "k5")
        cv.hline(70 - i * 4, 99 + i * 4, y, "k6")
        cv.hline(70 - i * 4, 99 + i * 4, y + 5, "k4")
    for (x, y, h) in [(10, 120, 26), (26, 126, 20), (160, 122, 28), (174, 130, 22), (40, 100, 14), (140, 98, 14)]:
        pine(cv, x, y, h)
    return cv


# ------------------------------------------------------------------ 9 赤崖谷
def chiya_valley(rnd):
    cv = Canvas(W, H)
    cv.vgrad(0, 100, ["g4", "p3", "v4", "v3"], solid=0.45)
    def strata(edge_fn, side, lit):
        body, hi, crev = ("v3", "v4", "v2") if lit else ("v1", "v2", "v0")
        y, layer = 0, 0
        while y < 112:
            hgt = 4 + (layer * 7) % 6
            off = ((layer * 5) % 9) - 4
            for yy_ in range(y, min(112, y + hgt)):
                xe = edge_fn(yy_) + off
                xs_ = range(0, max(0, xe)) if side == "L" else range(min(W, xe), W)
                for x in xs_:
                    cv.px(x, yy_, body)
                cv.px(xe - 1 if side == "L" else xe, yy_, crev if side == "L" else hi)
            xe = edge_fn(y) + off
            for x in (range(0, max(0, xe)) if side == "L" else range(min(W, xe), W)):
                cv.px(x, y, hi)
                cv.px(x, min(111, y + hgt - 1), crev)
            y += hgt
            layer += 1
    strata(lambda y: int(46 + 12 * math.sin(y * 0.06) + y * 0.15), "L", False)
    strata(lambda y: int(130 - 10 * math.sin(y * 0.07 + 1) - y * 0.12), "R", True)
    # 赤焰宮山門：石牌坊，火盆
    cv.stamp(68, 48, [
        "kkkkkkkkkkkkkkkkkkkkkkkkkkkk",
        ".kkkkkkkkkkkkkkkkkkkkkkkkkk.",
        "...kk......kkkkkk......kk...",
        "..kkkkkkkkkkkkkkkkkkkkkkkkk.",
        "...kk......kk..kk......kk...",
        "...kk......kk..kk......kk...",
        "...kk......kk..kk......kk...",
        "...kk......kk..kk......kk...",
        "...kk......kk..kk......kk...",
        "...kk......kk..kk......kk...",
        "...kk......kk..kk......kk...",
        "..kkkk....kkkkkkkk....kkkk..",
    ], {"k": "s0"})
    cv.hline(68, 95, 48, "s1")
    for x in (66, 96):
        cv.stamp(x, 54, [".f.", "fgf", "kkk", ".k.", ".k."], {"f": "v4", "g": "g4", "k": "k2"})
    cv.rect(0, 112, W, 28, "s1")
    road = mask_poly(W, H, [(70, 60), (92, 60), (130, 140), (40, 140)])
    yy = np.arange(H)[:, None]
    cv.a[road & (yy >= 60)] = ci("s2")
    cv.a[road & (yy >= 60) & bayer_mask(W, H, 0.25)] = ci("s1")
    for (x, y) in [(50, 120), (140, 126), (110, 134), (20, 130)]:
        cv.stamp(x, y, [".lm.", "lmmd", "mmdd"], {"l": "s2", "m": "v2", "d": "v1"})
    for (x, y) in [(60, 104), (100, 98), (120, 108)]:
        for i in range(0, 10, 3):
            cv.px(x + i, y - (i // 3) % 2, "v4")
    return cv


# ------------------------------------------------------------------ 10 百草谷
def baicao_valley(rnd):
    cv = Canvas(W, H)
    cv.vgrad(0, 70, ["a3", "a4", "a5", "p4"], solid=0.45)
    for (px, py, wl, wr, sd) in [(30, 30, 40, 40, 1), (150, 24, 40, 50, 2)]:
        mountain(cv, px, py, 70, wl, wr, "b3", "b2", "b1", seed=sd, jag=2, creases=3)
    fog(cv, 56, 70, "p4", 0.25)
    # 梯田藥圃（荒廢）
    for i, y in enumerate(range(70, 140, 12)):
        cv.rect(0, y, W, 12, "b3")
        cv.hline(0, W - 1, y, "b4")
        cv.rect(0, y + 9, W, 3, "w3"); cv.hline(0, W - 1, y + 9, "w4")
        for x in range(0, W, 6):
            if rnd.random() < 0.6:
                cv.stamp(x, y + 4, [".l.", "lml", ".d."], {"l": "b4", "m": "b3", "d": "b2"})
            if rnd.random() < 0.15:
                cv.px(x + 1, y + 3, rnd.choice(["v4", "g4", "p4", "d2"]))
    # 倒塌的藥廬
    house(cv, 100, 140, 94, 14, 8, wall="p1", roof=("w3", "w2", "w1"), upturn=1)
    cv.a[mask_poly(W, H, [(120, 76), (142, 76), (142, 86), (126, 84)])] = ci("b3")  # 屋頂塌陷
    cv.rect(124, 76, 18, 8, "a4")
    cv.line(122, 78, 140, 90, "w2")
    # 藥櫃抽屜殘片、晾藥竹匾
    cv.ellipse(40, 100, 60, 106, "w4"); cv.ellipse(42, 101, 58, 105, "g2")
    cv.vline(46, 106, 112, "w2"); cv.vline(54, 106, 112, "w2")
    for (x, y, h) in [(10, 92, 18), (168, 96, 22), (84, 86, 12)]:
        pine(cv, x, y, h, cols=("b3", "b2", "b1"))
    return cv


# ------------------------------------------------------------------ 11 中州官道
def zhongzhou_road(rnd):
    cv = Canvas(W, H)
    cv.vgrad(0, 70, ["a3", "a4", "a5", "p4"], solid=0.45)
    clouds(cv, [(40, 14, 40), (140, 22, 30)])
    for (px, py, wl, wr, sd) in [(60, 56, 70, 70, 1), (160, 58, 40, 40, 2)]:
        mountain(cv, px, py, 70, wl, wr, "a4", "a3", "a3", seed=sd, jag=1, creases=1, concave=0.7)
    cv.rect(0, 70, W, 70, "b3")
    cv.a[(np.arange(H)[:, None] > 70) & (np.arange(H)[:, None] < 76) & bayer_mask(W, H, 0.5)] = ci("b2")
    road = mask_poly(W, H, [(86, 70), (94, 70), (150, 140), (30, 140)])
    cv.a[road] = ci("p1")
    yy = np.arange(H)[:, None]
    cv.a[road & (yy > 110) & bayer_mask(W, H, 0.25)] = ci("p0")
    for t in np.linspace(0, 1, 9):  # 行道樹，透視排列
        y = int(72 + t ** 1.6 * 60)
        s = 0.2 + t
        for side in (-1, 1):
            x = int(90 + side * (8 + t ** 1.6 * 70))
            h = int(6 + 22 * s)
            cv.vline(x, y - h // 2, y, "w2")
            r = max(2, int(3 + 6 * s))
            cv.ellipse(x - r, y - h, x + r, y - h + int(r * 1.6), "b2")
            cv.ellipse(x - r, y - h, x + r // 2, y - h + int(r * 1.0), "b3")
    # 驛站
    house(cv, 120, 168, 84, 14, 8, wall="p2")
    cv.vline(172, 60, 84, "w2"); cv.stamp(173, 61, ["vvvv", "vgvv", "vvv.", "vv.."], {"v": "v2", "g": "g3"})
    cv.stamp(104, 96, [".kk.", "kmmd", "kmld", "kmmd", "kmld", "kkkk"], {"k": "k3", "m": "k6", "l": "k5", "d": "k4"})
    for (x, y, b) in [(84, 90, "p1"), (96, 104, "a2"), (78, 112, "k3")]:
        walker_tiny(cv, x, y, b)
    return cv


# ------------------------------------------------------------------ 12 天機閣遺址
def tianji_ruins(rnd):
    cv = Canvas(W, H)
    cv.vgrad(0, 120, ["d0", "d1", "a3", "a4", "a5"], solid=0.4)
    for (px, py, wl, wr, sd) in [(30, 40, 40, 40, 1), (150, 34, 50, 40, 2)]:
        mountain(cv, px, py, 110, wl, wr, "a3", "a2", "a1", seed=sd, jag=2, creases=0, concave=1.5)
    fog(cv, 84, 100, "a5", 0.25)
    fog(cv, 100, 110, "a5", 0.5)
    # 殘破的多層樓閣（歪斜）
    for i, (yb, w) in enumerate([(104, 44), (84, 36), (66, 28), (50, 20)]):
        x0 = 90 - w // 2 + i
        cv.rect(x0, yb - 14, w, 14, "w2")
        for x in range(x0 + 2, x0 + w, 5):
            cv.vline(x, yb - 13, yb - 1, "w1")
        cv.rect(x0 + 4, yb - 10, w - 8, 5, "k1")
        cols = hip_roof_cols(x0 - 6, x0 + w + 5, yb - 20, yb - 13, w // 3, upturn=3, turn_len=5)
        draw_tile_roof(cv, cols, tile=("k4", "k3", "k2"), ridge_h=1, finials=False)
    # 齒輪殘件
    for (cx, cy, r) in [(40, 118, 10), (140, 124, 7)]:
        R = radial(W, H, cx, cy, 1)
        ang = np.arctan2(*np.mgrid[0:H, 0:W][::-1] - np.array([cx, cy])[:, None, None][::-1])
        teeth = (np.cos(ang * 10) > 0.3) & (R <= r + 2)
        cv.a[(R <= r) | teeth] = ci("g1")
        cv.a[((R <= r) | teeth) & (np.mgrid[0:H, 0:W][1] < cx)] = ci("g2")
        cv.a[R <= r * 0.4] = ci("k2")
    cv.rect(0, 120, W, 20, "k4")
    cv.hline(0, W - 1, 120, "k5")
    return cv


# ------------------------------------------------------------------ 13 鳴劍台
def mingjian_terrace(rnd):
    cv = Canvas(W, H)
    cv.vgrad(0, 90, ["a2", "a3", "a4", "a5", "p4"], solid=0.4)
    cv.rect(0, 90, W, 50, "p4")
    cv.ellipse(18, 10, 30, 22, "p4")
    # 雲海
    for i, y in enumerate(range(70, 104, 6)):
        for x in range(0, W):
            yy = y + int(2 * math.sin(x * 0.09 + i))
            cv.vline(x, yy, yy + 6, "p4" if i % 2 == 0 else "k7")
            cv.px(x, yy, "p4")
    for (px, py, wl, wr, sd) in [(150, 40, 30, 30, 1), (20, 50, 20, 20, 2)]:
        mountain(cv, px, py, 76, wl, wr, "a4", "a3", "a3", seed=sd, jag=2, creases=2, concave=1.4)
    # 山頂石台（八角，透視）
    cv.poly([(20, 110), (50, 96), (130, 96), (160, 110), (130, 124), (50, 124)], "k6")
    cv.poly([(20, 110), (50, 124), (130, 124), (160, 110), (160, 116), (130, 132), (50, 132), (20, 116)], "k4")
    cv.line(20, 110, 50, 96, "k7"); cv.line(50, 96, 130, 96, "k7")
    for x in range(50, 131, 10):
        cv.vline(x, 124, 132, "k3")
    cv.poly([(0, 116), (20, 116), (50, 132), (130, 132), (160, 116), (W - 1, 120), (W - 1, 140), (0, 140)], "k2")
    # 插地之劍
    for (x, y, h) in [(64, 108, 10), (90, 104, 14), (116, 108, 10), (78, 116, 8), (104, 116, 8)]:
        cv.vline(x, y - h, y, "k7"); cv.vline(x + 1, y - h, y, "k5")
        cv.hline(x - 2, x + 3, y - h + 3, "g2"); cv.vline(x, y - h - 2, y - h, "w1")
    # 旗陣
    for (x, c) in [(30, "v2"), (150, "a2"), (44, "g3"), (136, "k3")]:
        cv.vline(x, 70, 112, "w2")
        cv.stamp(x + 1, 71, ["ccccc", "cccc.", "ccc..", "cc..."], {"c": c})
    return cv


IDS = ["huangsha_ridge", "laohe_bend", "liuquan_town", "tujiu_fort", "qili_beacon", "yanmen_pass", "xiliang_city",
       "nameless_temple", "chiya_valley", "baicao_valley", "zhongzhou_road", "tianji_ruins", "mingjian_terrace"]


def main(only=None):
    for i, lid in enumerate(IDS):
        if only and lid not in only:
            continue
        cv = globals()[lid](random.Random(500 + i))
        cv.save(f"assets/bg/loc_{lid}.png")


if __name__ == "__main__":
    main(sys.argv[1:])
