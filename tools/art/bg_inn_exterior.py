#!/usr/bin/env python3
"""客棧外景（主畫面）：assets/bg/inn_exterior_<season>_<day|night>.png，180×140。

作法：整張以「白天中性色」繪製 → 依季節換地面／樹／屋頂積雪等細節 → 套季節白天 LUT；
夜晚再套夜色 LUT，燈籠與窗光範圍改套燈下 LUT，最後蓋上發光體（燈籠、窗紙、門內）。
天空不經 LUT，每個季節晝夜各自繪製。規模（level）預留圖層：目前只產出 Lv1 破舊小店。
"""
import random, math, sys, os
import numpy as np
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from bg_lib import *

W, H = 180, 140
GROUND_Y = 107          # 客棧台基下緣（地面線）
SEASONS = ["winter", "spring", "summer", "autumn"]


# ---------------------------------------------------------------- 天空
def sky(season, time, rnd):
    cv = Canvas(W, H)
    if time == "night":
        stops = {"winter": ["k0", "a0", "a0", "d0", "a1", "d1"],
                 "spring": ["k0", "a0", "d0", "a1", "a1", "a2"],
                 "summer": ["k0", "d0", "d0", "d1", "d1", "d2"],
                 "autumn": ["k0", "a0", "d0", "d0", "d1", "d1"]}[season]
        cv.vgrad(0, 104, stops)
        # 銀河：一道斜向的淡帶
        yy, xx = np.mgrid[0:H, 0:W]
        band = np.abs((yy - 4) - (xx - 60) * 0.42) < 7
        band &= yy < 58
        band &= bayer_mask(W, H, 0.25, (1, 2))
        cv.a[band & (cv.a == ci(stops[1]))] = ci(stops[2])
        cv.a[band & (cv.a == ci(stops[2])) & (yy > 14)] = ci(stops[3])
        # 星星
        for i in range(70):
            x, y = rnd.randrange(W), int(rnd.random() ** 1.6 * 64)
            if (x - 26) ** 2 + (y - 16) ** 2 < 140:
                continue
            onband = abs((y - 4) - (x - 60) * 0.42) < 7
            c = rnd.choice(["k5", "k5", "a4", "k6"]) if not onband else rnd.choice(["k6", "a5"])
            cv.px(x, y, c)
        for (x, y) in [(70, 9), (118, 22), (156, 7), (96, 40), (140, 44), (52, 30)]:
            cv.px(x, y, "p4")
            for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                cv.px(x + dx, y + dy, "a4")
        # 月（左上，與光源一致）
        mx, my = 26, 16
        r = radial(W, H, mx + 0.5, my + 0.5, 1)
        cv.a[(r <= 12) & bayer_mask(W, H, 0.25)] = ci("a1")
        cv.a[(r <= 9) & bayer_mask(W, H, 0.5)] = ci("a1")
        cv.ellipse(mx - 5, my - 5, mx + 6, my + 6, "p4")
        cv.stamp(mx - 5, my - 5, [
            "....pppp....",
            "..pppppppp..",
            ".pppppppppp.",
            ".ppqqppppppr",
            "pppqppppppqr",
            "ppppppppqqqr",
            "pppppppppqrr",
            "ppqpppppppqr",
            ".pqqppppppr.",
            ".ppppppppqr.",
            "..ppppppqr..",
            "....pqqr....",
        ], {"p": "p4", "q": "p3", "r": "p2"})
    else:
        stops = {"winter": ["a3", "a4", "a4", "a5", "k7", "k7"],
                 "spring": ["a3", "a4", "a4", "a5", "a5", "p4"],
                 "summer": ["a3", "a4", "a5", "p3", "p3", "p2"],
                 "autumn": ["a2", "a3", "a4", "a5", "p3", "p3"]}[season]
        cv.vgrad(0, 104, stops)
        # 太陽在左上
        sx, sy = 28, 15
        if season == "summer":
            cv.ellipse(sx - 6, sy - 6, sx + 6, sy + 6, "p4")
            cv.ellipse(sx - 4, sy - 4, sx + 4, sy + 4, "g4")
        else:
            cv.ellipse(sx - 5, sy - 5, sx + 5, sy + 5, "p4" if season != "autumn" else "g4")
        # 雲：水墨長條雲，平底，上緣受光
        for (cx, cy, L) in [(96, 20, 34), (150, 34, 24), (60, 44, 18)]:
            if season == "winter":
                cy -= 2
            body = "p4" if season != "autumn" else "p3"
            und = "a5" if season in ("winter", "spring") else ("p2" if season == "summer" else "k7")
            cv.hline(cx - L // 2, cx + L // 2, cy, und)
            cv.hline(cx - L // 2 + 3, cx + L // 2 - 2, cy - 1, body)
            cv.hline(cx - L // 4, cx + L // 3, cy - 2, body)
            cv.hline(cx - L // 4 + 2, cx + 2, cy - 3, body)
            cv.hline(cx - L // 2 - 4, cx - L // 2 + 2, cy + 2, und)
    return cv


# ---------------------------------------------------------------- 遠景
def far_range(cv, season, rnd):
    snowy = season == "winter"
    spring_snow = season == "spring"
    sn = 5 if snowy else (2 if spring_snow else 0)
    # 最遠一層：淡藍山脊
    fl, fm, fs = {"winter": ("a5", "a4", "a4"), "spring": ("a5", "a4", "a4"), "summer": ("k7", "k6", "k6"),
                  "autumn": ("a5", "a4", "a4")}[season]
    hl, hm, hs = {"winter": ("a4", "a3", "a2"), "spring": ("b3", "b2", "b1"), "summer": ("p1", "p0", "w3"),
                  "autumn": ("p1", "p0", "w3")}[season]
    for (px, py, wl, wr, sd) in [(8, 66, 30, 26, 1), (52, 60, 34, 30, 2), (100, 64, 26, 34, 3), (150, 56, 30, 40, 4)]:
        mountain(cv, px, py, 90, wl, wr, fl, fm, fs, snow=(sn + 1) if sn else None,
                 snow_cols=("p4", "k7", "a5"), seed=sd, jag=1, creases=1)
    # 山腳霧帶（水墨留白）
    m = np.zeros((H, W), bool); m[84:91, :] = True
    m &= cv.a >= 0
    cv.a[m & bayer_mask(W, H, 0.25)] = ci("p4")
    # 中景：低矮的黃土梁（圓頂、緩坡）
    for (px, py, wl, wr, sd) in [(34, 80, 56, 44, 11), (160, 73, 34, 40, 12), (100, 86, 30, 26, 13)]:
        mountain(cv, px, py, 100, wl, wr, hl, hm, hs, snow=sn + 1 if sn and season == "winter" else None,
                 snow_cols=("p4", "k7", "a4"), seed=sd, jag=0, creases=2, concave=0.6, drift=0.8)
    # 烽燧：右側土梁頂（夯土高台，頂上女牆）
    bx, by = 160, 74
    cv.stamp(bx - 5, by - 13, [
        "..m.m.m.m..",
        "..lllllmd..",
        "..llllmmd..",
        "...lllmd...",
        "...llmmd...",
        "...llmdd...",
        "...lllmd...",
        "..llllmdd..",
        "..lllmmdd..",
        "..lllmmdd..",
        ".llllmmddd.",
        ".lllmmmddd.",
        "lllllmmdddd",
    ], {"l": "p1", "m": "p0", "d": "w3"})
    if snowy:
        cv.hline(bx - 3, bx + 3, by - 12, "p4")
        cv.px(bx - 3, by - 13, "p4"); cv.px(bx - 1, by - 13, "p4"); cv.px(bx + 1, by - 13, "p4")
    # 更遠的另一座殘燧（小）
    cv.stamp(98, 61, [".lm.", "llmd", "llmd", "lmmd"], {"l": "a5", "m": "a4", "d": "a3"})
    # 近丘（地面接縫）
    top = smooth_steps([int(97 + 3 * math.sin(x * 0.045 + 1.2) + 2 * math.sin(x * 0.13)) for x in range(W)], 1)
    for x in range(W):
        cv.vline(x, top[x], 104, "k7" if snowy else ("b3" if season in ("spring", "summer") else "p1"))
        cv.px(x, top[x], "p4" if snowy else ("b4" if season in ("spring", "summer") else "p2"))


# ---------------------------------------------------------------- 地面
def ground(cv, season, rnd):
    base = {"winter": ("p4", "k7", "a5"), "spring": ("b3", "b2", "w4"), "summer": ("p2", "p1", "p0"),
            "autumn": ("p1", "p0", "w4")}[season]
    hi, mid, lo = base
    cv.rect(0, 103, W, H - 103, hi)
    # 地面明暗：遠處淺、近處略深（大面積才用抖色）
    m = np.zeros((H, W), bool); m[126:, :] = True
    cv.dither(m, hi, mid, 0.25)
    m = np.zeros((H, W), bool); m[133:, :] = True
    cv.dither(m, hi, mid, 0.5)
    # 雪堆／土坎：前景幾道起伏
    for (x0, x1, y) in [(0, 26, 128), (140, 180, 124), (100, 128, 134)]:
        for x in range(x0, x1):
            t = (x - x0) / (x1 - x0)
            hh = int(round(3 * math.sin(t * math.pi)))
            cv.vline(x, y - hh, y, hi)
            cv.px(x, y + 1, mid)
            if x > x0 + (x1 - x0) * 0.55:
                cv.px(x, y - hh, hi)
                cv.px(x, y + 1, lo)
    # 客棧投影：右下方
    shadow = np.zeros((H, W), bool)
    shadow[GROUND_Y:GROUND_Y + 3, 22:132] = True
    shadow[GROUND_Y + 3:GROUND_Y + 5, 40:136] = True
    cv.a[shadow] = ci(mid)
    cv.a[shadow & np.roll(np.roll(bayer_mask(W, H, 0.5), 0, 0), 0, 1) & (np.arange(H)[:, None] == GROUND_Y)] = ci(lo)
    # 門前小路：踩實的窄徑＋兩道車轍
    path = {"winter": ("p3", "k7", "a5"), "spring": ("w4", "w3", "p1"), "summer": ("p1", "p0", "w4"),
            "autumn": ("p0", "w4", "w3")}[season]
    for y in range(GROUND_Y + 1, H):
        t = (y - GROUND_Y) / (H - GROUND_Y)
        hw = int(6 + t * 7)
        cx = 72 + int(t * 4)
        cv.hline(cx - hw, cx + hw, y, path[0])
        if (y + cx) % 3:
            cv.px(cx - hw - 1, y, path[1])
        cv.px(cx + hw + 1, y, path[1])
    for (x0, x1) in [(58, 40), (92, 124)]:  # 車轍：自門前往左下、右下分開
        for y in range(GROUND_Y + 2, H):
            t = (y - GROUND_Y) / (H - GROUND_Y)
            x = int(round(x0 + (x1 - x0) * t * t))
            cv.px(x, y, path[2]); cv.px(x + 1, y, path[1])
    for i, y in enumerate(range(GROUND_Y + 4, H - 2, 4)):  # 腳印
        x = 70 + (i % 2) * 4 + int((y - GROUND_Y) * 0.12)
        cv.px(x, y, path[2]); cv.px(x, y + 1, path[1])
    # 石塊
    for (x, y) in [(10, 117), (158, 133), (34, 137)]:
        cv.stamp(x, y, [".lm.", "lmmd", "mmdd"], {"l": "k6", "m": "k4", "d": "k3"})
        if season == "winter":
            cv.stamp(x, y - 1, [".pp.", "pp.."], {"p": "p4"})


# ---------------------------------------------------------------- 客棧本體（Lv1 破舊小店）
def inn(cv, season, level, rnd):
    winter = season == "winter"
    L = Canvas(W, H)  # 先畫在獨立圖層上，以便描邊
    # 台基
    L.rect(20, 104, 105, 4, "k5")
    L.hline(20, 124, 104, "k6")
    for x in range(22, 124, 7):
        L.vline(x, 105, 107, "k4")
    L.hline(20, 124, 107, "k3")
    # 一樓牆：夯土／白灰，橫向版築紋
    L.rect(22, 74, 101, 30, "p2")
    for y in range(78, 104, 5):
        L.hline(22, 122, y, "p1")
    # 牆面剝落（破舊）：露出土坯
    for (x, y, rows) in [(26, 80, ["..pp", ".ppw", "pwwp", ".pp."]), (112, 92, [".pp.", "ppwp", "pww.", ".p.."]),
                         (100, 77, ["pp", "pw"])]:
        L.stamp(x, y, rows, {"p": "p1", "w": "w4"})
    # 柱子
    for x in (22, 56, 87, 121):
        L.rect(x, 74, 2, 30, "w3")
        L.vline(x, 74, 103, "w4")
    # 簷下陰影帶
    L.rect(22, 74, 101, 2, "p0")
    L.hline(22, 122, 76, "p1")
    # 門：敞開，內有門簾
    L.rect(62, 84, 21, 20, "w0")
    L.rect(60, 82, 25, 2, "w3")  # 門楣
    L.hline(60, 84, 82, "w4")
    L.rect(60, 84, 2, 20, "w3"); L.rect(83, 84, 2, 20, "w2")
    L.vline(60, 84, 103, "w4")
    # 兩扇門板摺在內側
    L.rect(62, 84, 3, 20, "w2"); L.vline(62, 84, 103, "w3")
    L.rect(80, 84, 3, 20, "w1"); L.vline(82, 84, 103, "w2")
    for y in (88, 95, 100):
        L.hline(62, 64, y, "w1"); L.hline(80, 82, y, "w0")
    # 門簾（半截，石青棉簾，中間開縫）
    L.rect(65, 84, 15, 8, "a2")
    L.hline(65, 79, 84, "a3")
    L.vline(72, 85, 91, "a1")
    L.hline(65, 71, 91, "a1"); L.hline(73, 79, 91, "a1")
    L.px(65, 85, "a3"); L.px(66, 85, "a3")
    # 門檻
    L.rect(60, 103, 25, 1, "w2")
    # 一樓窗（直欞窗）
    for (wx, wy, ww, wh) in [(29, 84, 21, 12), (94, 84, 21, 12)]:
        L.rect(wx - 1, wy - 1, ww + 2, wh + 2, "w3")
        L.hline(wx - 1, wx + ww, wy - 1, "w4")
        L.rect(wx, wy, ww, wh, "p3")
        for x in range(wx + 1, wx + ww, 3):
            L.vline(x, wy, wy + wh - 1, "w2")
        L.hline(wx, wx + ww - 1, wy + wh // 2, "w2")
        L.rect(wx - 2, wy + wh + 1, ww + 4, 1, "w4")  # 窗台
        L.hline(wx - 2, wx + ww + 1, wy + wh + 2, "w2")
    # 破窗紙補丁
    L.rect(98, 86, 2, 2, "p1"); L.px(106, 91, "p1"); L.px(107, 91, "p1")
    L.rect(36, 89, 2, 2, "p1")
    # 腰簷（一、二樓之間的披簷）
    cols = hip_roof_cols(12, 132, 64, 74, 6, upturn=3, turn_len=9)
    draw_tile_roof(L, cols, ridge_h=1, finials=False, broken=[(40, 68), (101, 70)])
    # 二樓：退縮的木構樓層，前有欄杆
    L.rect(30, 46, 85, 18, "w4")
    for x in range(30, 115):
        L.px(x, 46, "w3")
    for x in (30, 51, 72, 93, 113):
        L.rect(x, 46, 2, 18, "w3"); L.vline(x, 46, 63, "w5" if x != 113 else "w2")
    # 二樓窗（三扇格窗，左邊一扇關、中間一扇半開）
    for i, (wx, open_) in enumerate([(35, False), (56, True), (77, False), (98, False)]):
        ww = 12
        L.rect(wx - 1, 49, ww + 2, 10, "w2")
        L.rect(wx, 50, ww, 8, "p3")
        for x in range(wx + 2, wx + ww, 3):
            L.vline(x, 50, 57, "w3")
        for y in (52, 55):
            L.hline(wx, wx + ww - 1, y, "w3")
        if open_:
            L.rect(wx, 50, 6, 8, "w0")
            L.vline(wx + 5, 50, 57, "w2")
    # 欄杆
    L.rect(28, 59, 89, 1, "w5")
    L.rect(28, 60, 89, 4, "w3")
    for x in range(29, 116, 3):
        L.vline(x, 60, 63, "w2")
    L.hline(28, 116, 63, "w2")
    L.px(77, 59, "w2"); L.px(78, 59, "w2")  # 欄杆斷口
    # 主屋頂
    cols = hip_roof_cols(16, 128, 28, 46, 22, upturn=4, turn_len=11)
    draw_tile_roof(L, cols, ridge_h=2, broken=[(48, 38), (88, 34), (91, 41)])
    # 煙囪（廚房在右後）
    L.rect(104, 20, 5, 9, "k4"); L.vline(104, 20, 28, "k5"); L.vline(108, 20, 28, "k3")
    L.hline(103, 109, 19, "k5"); L.hline(103, 109, 20, "k3")
    # 匾額（空白讓介面疊字；只畫框與木紋）
    L.rect(52, 77, 41, 8, "w1")
    L.hline(52, 92, 77, "w3"); L.vline(52, 77, 84, "w3")
    L.hline(53, 92, 84, "w0"); L.vline(92, 78, 84, "w0")
    L.rect(54, 79, 37, 4, "k1")
    for x in range(56, 90, 9):  # 褪色的金字痕跡（非文字）
        L.rect(x, 80, 5, 2, "g0")
        L.px(x + 1, 80, "g1"); L.px(x + 3, 81, "g1")
    L.px(91, 79, "w2"); L.px(90, 83, "w2")  # 裂痕
    # 描邊：背光側壓暗
    L.selout(dark=-1, light=0)
    cv.paste(L)

    # 柴房（右側披屋）
    S = Canvas(W, H)
    S.rect(140, 86, 38, 18, "w3")
    for x in range(140, 178, 4):
        S.vline(x, 86, 103, "w2")
        S.vline(x + 1, 86, 103, "w4")
    S.rect(146, 90, 24, 14, "w0")  # 開口
    for (x, y) in [(147, 98), (152, 98), (157, 98), (162, 98), (149, 94), (154, 94), (159, 94), (164, 94),
                   (147, 101), (152, 101), (157, 101), (162, 101), (166, 101)]:  # 堆柴截面
        S.stamp(x, y, [".ww.", "wggw", ".ww."], {"w": "w3", "g": "w5"})
    # 斜披屋頂（茅草＋木板）
    for x in range(137, 180):
        t = (x - 137) / 43
        y0 = int(80 + t * 6)
        S.vline(x, y0, y0 + 3, "w2")
        S.px(x, y0, "w5" if x % 3 else "w4")
        S.px(x, y0 + 1, "w4")
        S.px(x, y0 + 4, "w1")
    S.selout(dark=-1, light=0)
    cv.paste(S)
    # 酒罈（門右）
    for (x, y) in [(88, 97), (95, 99)]:
        cv.stamp(x, y, [
            ".kkk.",
            "vvvvv",
            "lmmmd",
            "lmmdd",
            ".mdd.",
        ], {"k": "k3", "v": "v2", "l": "w4", "m": "w3", "d": "w2"})
    # 拴馬石樁（門左）
    cv.stamp(48, 96, [".l.", "lmd", ".m.", ".m.", ".md", ".md", "lmd", "kkk"], {"l": "k6", "m": "k5", "d": "k3", "k": "k3"})
    # 酒旗（右，竹竿）：白底紅邊，中間一圈墨痕（不寫字，留給介面）
    for y in range(24, GROUND_Y + 1):
        cv.px(133, y, "w4"); cv.px(134, y, "w2")
    cv.px(133, 23, "w5")
    cv.hline(124, 134, 26, "w5"); cv.hline(124, 134, 27, "w3")
    flag = [
        "vvvvvvvv",
        "vppppppd",
        "vppkkppd",
        "vpkppkpd",
        "vpkppkpd",
        "vppkkppd",
        "vppppppd",
        "vppppppd",
        "vppppppd",
        "vppppppd",
        "vpppppp.",
        "vppppp..",
        "vvpvpv..",
        ".v..v...",
    ]
    cv.stamp(125, 28, flag, {"v": "v2", "p": "p3", "d": "v1", "k": "k3"})
    # 燈籠（白天不亮）
    for (lx, ly) in LANTERNS:
        cv.vline(lx + 2, 75, ly - 1, "k2")
        cv.stamp(lx, ly, LANTERN_ROWS, {"t": "k2", "r": "v3", "m": "v2", "d": "v1", "h": "v4", "f": "g2"})


LANTERNS = [(46, 77), (95, 77)]
LANTERN_ROWS = [
    ".ttt.",
    "hrrmd",
    "hrmmd",
    "rrmmd",
    "hrmmd",
    ".mmd.",
    ".ttt.",
    "..f..",
]
LANTERN_LIT = {"t": "k2", "r": "g3", "m": "v4", "d": "v3", "h": "g4", "f": "g3"}


def foreground(cv, season, rnd):
    """前景：左下一段木柵欄、右下一輛板車（框住畫面、留出中下方給介面）。"""
    F = Canvas(W, H)
    for i, x in enumerate(range(1, 34, 8)):
        y0 = 117 + i // 2
        F.rect(x, y0, 2, 14, "w3"); F.vline(x, y0, y0 + 13, "w4")
        F.px(x, y0 - 1, "w4")
    for (y, d) in ((120, 0), (126, 0)):
        for x in range(0, 36):
            yy = y + x // 16
            F.px(x, yy, "w4"); F.px(x, yy + 1, "w2")
    F.selout(dark=-1, light=0)
    cv.paste(F)
    C = Canvas(W, H)
    # 板車：車板、車轅、車輪（側視）
    C.rect(142, 118, 30, 3, "w4"); C.hline(142, 171, 118, "w5"); C.hline(142, 171, 120, "w2")
    for x in range(144, 172, 5):
        C.vline(x, 114, 117, "w3")
    C.hline(143, 171, 114, "w4")
    C.line(142, 119, 128, 125, "w3"); C.line(142, 120, 128, 126, "w2")
    C.stamp(150, 117, [
        "..kkkkk..",
        ".kw.w.wk.",
        "kw.w.w.wk",
        "k.wwkww.k",
        "kwwkkkwwk",
        "k.wwkww.k",
        "kw.w.w.wk",
        ".kw.w.wk.",
        "..kkkkk..",
    ], {"k": "w2", "w": "w4"})
    C.selout(dark=-1, light=0)
    cv.paste(C)
    if season == "winter":
        cv.hline(143, 171, 113, "p4"); cv.hline(145, 169, 112, "p4")
        for x in range(1, 34, 8):
            cv.px(x, 116 + (x // 8) // 2, "p4"); cv.px(x + 1, 116 + (x // 8) // 2, "p4")
        for x in range(0, 36, 2):
            cv.px(x, 119 + x // 16, "p4")
    elif season == "autumn":
        cv.stamp(146, 109, ["..gGg..", ".gGgGg.", "gGgggGg"], {"g": "g3", "G": "g2"})  # 一車收成的玉米


def tree(cv, season, rnd):
    """左側老柳樹：冬枯、春抽新綠、夏濃蔭、秋黃葉。"""
    T = Canvas(W, H)
    tips = bare_tree(T, 7, GROUND_Y + 1, 28, seed=7, depth=6, spread=0.75, lean=-0.05)
    # 樹根
    T.stamp(2, GROUND_Y - 1, ["w2w2w..", "ww22www"], {"w": "w2", "2": "w1"})
    if season == "winter":
        T.selout(dark=-1, light=0)
        cv.paste(T)
        for (x, y) in tips:
            if rnd.random() < 0.6:
                cv.px(x, y - 1, "p4")
        # 枝上積雪：主枝上緣
        ys, xs = np.nonzero(T.a >= 0)
        for y, x in zip(ys, xs):
            if T.get(x, y - 1) < 0 and rnd.random() < 0.55 and y < GROUND_Y - 6:
                cv.px(x, y - 1, "p4")
        return
    cv.paste(T)
    leaf = {"spring": ("b4", "b3", "b2"), "summer": ("b3", "b2", "b1"), "autumn": ("g3", "g2", "w3")}[season]
    r0 = {"spring": 2.2, "summer": 3.2, "autumn": 2.0}[season]
    keep = {"spring": 1.0, "summer": 1.0, "autumn": 0.7}[season]
    # 樹冠：每個枝梢一團葉（左上受光、右下背光），再垂下幾條柳絲
    yy, xx = np.mgrid[0:H, 0:W]
    crown = np.zeros((H, W), bool)
    for (x, y) in tips:
        if rnd.random() > keep:
            continue
        crown |= radial(W, H, x, y + 1, r0 + 0.6, r0) <= 1
    for (x, y) in tips:
        if rnd.random() > keep:
            continue
        for dx in (-1, 0, 1):
            if rnd.random() < 0.3:
                continue
            n = int(r0 * 2 + rnd.randint(3, 9) + (4 if season == 'spring' else 0))
            for k in range(n):
                py_ = y + int(r0) + k
                px_ = x + dx * 2 + (k // 5 if dx >= 0 else 0)
                if py_ < GROUND_Y - 8 and 0 <= px_ < W:
                    crown[py_, px_] = True
    crown &= yy < GROUND_Y - 6
    pad = np.pad(crown, 1)
    up = ~pad[0:H, 1:W + 1]; lf = ~pad[1:H + 1, 0:W]
    dn = ~pad[2:H + 2, 1:W + 1]; rt = ~pad[1:H + 1, 2:W + 2]
    cv.a[crown] = ci(leaf[1])
    cv.a[crown & (up | lf) & ~(dn & rt)] = ci(leaf[0])
    cv.a[crown & dn & ~up] = ci(leaf[2])
    cv.a[crown & rt & ~lf & ~up] = ci(leaf[2])
    if season == "autumn":
        for i in range(18):  # 地上落葉
            x = rnd.randint(0, 50); y = rnd.randint(GROUND_Y, 124)
            cv.px(x, y, rnd.choice(["g2", "g3", "w4", "v3"]))


def season_details(cv, season, time, rnd):
    if season == "winter":
        # 屋頂積雪：主屋頂、腰簷、柴房、窗台、匾額上緣
        snow_band(cv, 16, 128, 26, 46, 22, depth=6, upturn=4, turn_len=11, rnd=rnd)
        snow_band(cv, 12, 132, 63, 74, 6, depth=4, upturn=3, turn_len=9, rnd=rnd)
        for x in range(137, 180):
            t = (x - 137) / 43
            y0 = int(80 + t * 6)
            cv.px(x, y0 - 1, "p4"); cv.px(x, y0, "p4" if x % 5 else "k7")
        for (x0, x1, y) in [(27, 51, 97), (92, 116, 97), (52, 92, 76), (28, 116, 58), (124, 134, 25)]:
            cv.hline(x0, x1, y, "p4")
        for (lx, ly) in LANTERNS:
            cv.hline(lx + 1, lx + 3, ly - 1, "p4")
        # 冰柱
        for x in [20, 27, 41, 55, 66, 79, 93, 108, 120, 126]:
            n = 1 + (x * 7) % 3
            cv.vline(x, 47, 46 + n, "a5"); cv.px(x, 47, "p4")
        for x in [18, 33, 52, 85, 99, 117, 129]:
            n = 1 + (x * 5) % 3
            cv.vline(x, 75, 74 + n, "a5")
        # 炊煙
        smoke(cv, 106, 18, rnd, ("k7", "k6"), n=6)
    elif season == "spring":
        # 屋簷下的燕巢、門邊新草
        cv.stamp(117, 75, ["wwww", ".ww."], {"w": "w3"})
        for x in range(0, W, 3):
            if rnd.random() < 0.5 and not (55 < x < 95):
                cv.px(x, GROUND_Y + rnd.randint(1, 20), "b4")
        geese(cv, [(120, 18), (128, 22), (112, 22), (136, 26), (104, 26)], "k3")
    elif season == "summer":
        # 熱浪：遠處地平線上幾道斷續的亮線（靜態示意，動態版本在 fx）
        for (x0, y, L) in [(10, 92, 14), (40, 94, 20), (90, 91, 16), (140, 93, 22), (70, 96, 10)]:
            for x in range(x0, x0 + L):
                if (x // 2) % 2 == 0:
                    cv.px(x, y, "p3")
        # 窗下竹簾（夏天）
        for wx in (29, 94):
            cv.rect(wx, 84, 21, 6, "g2")
            for y in range(84, 90, 2):
                cv.hline(wx, wx + 20, y, "g1")
        smoke(cv, 106, 18, rnd, ("p3", "k7"), n=3)
    elif season == "autumn":
        # 屋簷下掛的辣椒串與玉米
        for x in (34, 41, 104, 111):
            for y in range(76, 84):
                cv.px(x, y, "v3" if y % 2 else "v2")
            cv.px(x, 75, "b2")
        cv.stamp(117, 76, ["gg", "gG", "gg", "Gg", "gg"], {"g": "g3", "G": "g2"})
        geese(cv, [(140, 20), (132, 24), (148, 24), (124, 28)], "k3")
        smoke(cv, 106, 18, rnd, ("k7", "k6"), n=4)


def snow_band(cv, x0, x1, y_ridge, y_eave, inset, depth, upturn, turn_len, rnd):
    cols = hip_roof_cols(x0, x1, y_ridge, y_eave, inset, upturn, turn_len)
    for x, (t, b) in cols.items():
        d = depth + (1 if (x * 13) % 7 == 0 else 0) - (1 if (x * 5) % 9 == 0 else 0)
        top = t - 2
        for y in range(top, min(b - 1, t + d)):
            cv.px(x, y, "p4")
        # 下緣陰影一像素
        yb = min(b - 1, t + d)
        if yb < b - 1:
            cv.px(x, yb, "a5")
        # 簷口積雪蓋住瓦當
        cv.px(x, b - 2, "p4" if (x % 4) else "k7")


def smoke(cv, x, y, rnd, cols, n=5):
    """炊煙：自煙囪升起、往右上飄散的幾團，越高越大，最上兩團以棋盤格淡出。"""
    for i in range(n):
        cx = x + i * 2 + (1 if i % 2 else 0)
        cy = y - 1 - i * 3
        r = 1.5 + i * 0.45
        m = radial(W, H, cx, cy, r + 0.3, r) <= 1
        lit = m & (radial(W, H, cx + 1, cy + 1, r + 0.3, r) > 1)
        if i >= n - 2:
            chk = ((np.mgrid[0:H, 0:W][0] + np.mgrid[0:H, 0:W][1]) % 2 == 0)
            m &= chk
            lit &= chk
        cv.a[m] = ci(cols[1])
        cv.a[m & ~lit] = ci(cols[1])
        cv.a[lit] = ci(cols[0])
        # 上一團留一點受光邊
        cv.a[m & (radial(W, H, cx - 1, cy - 1, r + 0.3, r) > 1)] = ci(cols[0])


def geese(cv, pts, c):
    for (x, y) in pts:
        cv.stamp(x, y, ["k.k", ".k."], {"k": c})


def lights(cv, season, rnd):
    """夜：燈籠照亮牆面、門口與窗下地面（燈下 LUT 範圍）。"""
    inner = np.zeros((H, W), bool)
    outer = np.zeros((H, W), bool)
    yy, xx = np.mgrid[0:H, 0:W]
    for (lx, ly) in LANTERNS:
        i, o = light_pool(W, H, lx + 2, ly + 4, 9, 11, ring=2)
        keep = yy >= 76
        inner |= i & keep; outer |= o & keep
    # 門口光：梯形往下展開
    for y in range(GROUND_Y - 4, GROUND_Y + 16):
        t = max(0, (y - GROUND_Y) / 16)
        x0, x1 = int(61 - t * 10), int(84 + t * 12)
        inner[y, x0 + 2:x1 - 1] = True
        for x in (x0, x0 + 1, x1 - 1, x1):
            if (x + y) % 2 == 0:
                outer[y, x] = True
    for y in range(GROUND_Y + 16, GROUND_Y + 18):
        for x in range(50, 97):
            if (x + y) % 2 == 0:
                outer[y, x] = True
    # 窗下地面
    for (wx0, wx1) in [(29, 50), (94, 115)]:
        for y in range(GROUND_Y + 1, GROUND_Y + 6):
            t = (y - GROUND_Y) / 6
            inner[y, wx0 + int(t * 3):wx1 - int(t * 3)] = y < GROUND_Y + 4
            for x in range(wx0 - 2, wx1 + 2):
                if (x + y) % 2 == 0 and not inner[y, x]:
                    outer[y, x] = True
    return inner, outer


def emissive(cv, season):
    # 一樓窗紙
    for (wx, wy, ww, wh) in [(29, 84, 21, 12), (94, 84, 21, 12)]:
        for y in range(wy, wy + wh):
            for x in range(wx, wx + ww):
                cur = cv.get(x, y)
                if cur in (ci("g3"), ci("p3"), ci("g2"), ci("d1"), ci("a3")) or NAMES[cur][0] in "gp":
                    cv.px(x, y, "g4" if y < wy + wh // 2 else "g3")
    # 二樓：右兩扇亮，左一扇暗
    for wx in (77, 98):
        for y in range(50, 58):
            for x in range(wx, wx + 12):
                if NAMES[cv.get(x, y)] in ("g3", "g2", "g4", "p3", "d1", "a3", "p2"):
                    cv.px(x, y, "g3" if y > 53 else "g4")
    # 半開窗內的燭光
    cv.rect(56, 51, 5, 7, "w1"); cv.px(58, 54, "g3"); cv.px(58, 53, "g4")
    # 門內：暖光與桌椅剪影
    cv.rect(65, 92, 15, 11, "g2")
    cv.rect(65, 92, 15, 2, "g1")
    cv.stamp(66, 96, ["wwwwwwwww....", ".w.....w.....", ".w.....w..k..", ".......k.kkk."], {"w": "w1", "k": "w0"})
    cv.hline(65, 79, 102, "g1")
    # 燈籠
    for (lx, ly) in LANTERNS:
        cv.stamp(lx, ly, LANTERN_ROWS, LANTERN_LIT)


def render(season, time, level=1):
    rnd = random.Random(hash((season, time)) & 0xffff if False else SEASONS.index(season) * 10 + (time == "night"))
    s = sky(season, time, random.Random(42 + SEASONS.index(season)))
    scene = Canvas(W, H)
    far_range(scene, season, random.Random(3))
    ground(scene, season, random.Random(4))
    inn(scene, season, level, random.Random(6))
    tree(scene, season, random.Random(5))
    foreground(scene, season, random.Random(8))
    season_details(scene, season, time, random.Random(7))
    if time == "day":
        scene.remap(LUT_SEASON_DAY[season])
    else:
        day = scene.copy()
        scene.remap(compose_lut(LUT_SEASON_DAY[season], LUT_NIGHT, LUT_SEASON_NIGHT[season]))
        inner, outer = lights(scene, season, rnd)
        lamp = day.copy().remap(compose_lut(LUT_SEASON_DAY[season], LUT_LAMP))
        m = (inner | outer) & (day.a >= 0)
        scene.a[m] = lamp.a[m]
        emissive(scene, season)
    s.paste(scene)
    return s


def main():
    out = []
    for season in SEASONS:
        for time in ("day", "night"):
            cv = render(season, time)
            p = f"assets/bg/inn_exterior_{season}_{time}.png"
            cv.save(p)
            out.append(p)
    return out


if __name__ == "__main__":
    only = sys.argv[1:]
    if only:
        s, t = only[0], only[1]
        render(s, t).save(f"assets/bg/inn_exterior_{s}_{t}.png")
    else:
        main()
