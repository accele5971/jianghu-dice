#!/usr/bin/env python3
"""客棧內景（大堂）：assets/bg/inn_interior_<day|night>.png，180×140。

一點透視（消失點約在 (90, 44)）：左牆背光、右牆受光（光源左上）。
左：樓梯靠後牆往左上通二樓；中：通往後廚的布簾門；右：櫃台與酒罈架、水牌。
前景兩張方桌；中下方留空給人物站位。夜晚套夜色 LUT，燭火與燈籠範圍套燈下 LUT。
"""
import random, math, sys, os
import numpy as np
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from bg_lib import *

W, H = 180, 140
BX0, BX1, BY0, BY1 = 24, 156, 14, 84   # 後牆範圍
VP = (90, 44)


def room(cv):
    # 天花板：暗色樓板＋三道橫樑（越近越粗）
    cv.poly([(0, 0), (W - 1, 0), (BX1, BY0), (BX0, BY0)], "w1")
    for (y, t) in [(1, 3), (7, 2), (11, 1)]:
        cv.rect(0, y, W, t, "w2")
        cv.hline(0, W - 1, y, "w3")
    m = mask_poly(W, H, [(0, 0), (W - 1, 0), (BX1, BY0), (BX0, BY0)])
    cv.a[~m & (np.arange(H)[:, None] < BY0)] = T
    # 後牆：上半白灰、下半木板護牆
    cv.rect(BX0, BY0, BX1 - BX0, BY1 - BY0, "p2")
    cv.rect(BX0, 62, BX1 - BX0, BY1 - 62, "w3")
    for x in range(BX0, BX1, 5):
        cv.vline(x, 63, BY1 - 1, "w2")
    cv.hline(BX0, BX1 - 1, 62, "w4"); cv.hline(BX0, BX1 - 1, 61, "w2")
    # 牆上水漬與裂縫（破舊）
    for (x, y) in [(60, 22), (61, 23), (61, 24), (138, 50), (139, 51), (140, 51)]:
        cv.px(x, y, "p1")
    # 梁柱
    cv.rect(BX0, BY0, BX1 - BX0, 4, "w2"); cv.hline(BX0, BX1 - 1, BY0, "w4"); cv.hline(BX0, BX1 - 1, BY0 + 3, "w1")
    for x in (BX0, 70, 104, BX1 - 3):
        cv.rect(x, BY0 + 4, 3, BY1 - BY0 - 4, "w3"); cv.vline(x, BY0 + 4, BY1 - 1, "w4"); cv.vline(x + 2, BY0 + 4, BY1 - 1, "w2")
    # 左牆（背光）
    cv.poly([(0, 0), (BX0 - 1, BY0), (BX0 - 1, BY1), (0, 112)], "p1")
    m = mask_poly(W, H, [(0, 0), (BX0 - 1, BY0), (BX0 - 1, BY1), (0, 112)])
    yy, xx = np.mgrid[0:H, 0:W]
    lower = m & (yy > 62 + (BX0 - xx) * 0.9)
    cv.a[lower] = ci("w2")
    # 右牆（受光）
    cv.poly([(W - 1, 0), (BX1, BY0), (BX1, BY1), (W - 1, 112)], "p3")
    m = mask_poly(W, H, [(W - 1, 0), (BX1, BY0), (BX1, BY1), (W - 1, 112)])
    cv.a[m & (yy > 62 + (xx - BX1) * 0.9)] = ci("w4")
    cv.line(BX1, 62, W - 1, 84, "w5")
    # 地面：青磚，往消失點收；橫縫依透視越近越疏
    cv.poly([(0, 112), (BX0, BY1), (BX1, BY1), (W - 1, 112), (W - 1, H - 1), (0, H - 1)], "k5")
    cv.rect(0, 112, W, H - 112, "k5")
    rows = [BY1 + 1, 88, 92, 97, 103, 110, 119, 130]
    for k in range(len(rows) - 1):
        y0, y1 = rows[k], rows[k + 1]
        cv.hline(0, W - 1, y1, "k4")
        for y in range(y0, y1):
            if cv.get(5, y) < 0 and y < 112:
                pass
        # 每列磚錯縫
        for i in range(-16, 18):
            off = 0.5 if k % 2 else 0
            xb = 90 + (i + off) * 16
            xt = BX0 + (BX1 - BX0) * ((i + off) + 16) / 33
            for (x, y) in line_pts(int(xb), H - 1, int(xt), BY1):
                if y0 < y < y1:
                    cv.px(x, y, "k4")
        # 磚面受光：左上一像素亮邊
    ys, xs = np.nonzero(cv.a == ci("k4"))
    for y, x in zip(ys, xs):
        if y > BY1 and cv.get(x + 1, y + 1) == ci("k5") and (x + y) % 3 == 0:
            cv.px(x + 1, y + 1, "k6")
    m = np.zeros((H, W), bool); m[BY1 + 1:BY1 + 6, :] = True
    m &= cv.a == ci("k5")
    cv.a[m & bayer_mask(W, H, 0.5)] = ci("k4")
    cv.hline(BX0, BX1 - 1, BY1, "w1")  # 牆腳


def stairs(cv):
    """樓梯：自 (66, 84) 往左上到 (26, 24)，木扶手與欄杆，梯下堆雜物。"""
    S = Canvas(W, H)
    n = 12
    for i in range(n):
        x = 66 - i * 3 - 3
        y = BY1 - i * 5 - 5
        S.rect(x, y, 3 + (n - i) * 0, 5, "w3")   # 踏板側面
        S.rect(x - 3, y, 4, 1, "w5")             # 踏面
        S.rect(x - 3, y + 1, 4, 4, "w4")
        S.vline(x - 3, y + 1, y + 4, "w3")
    # 樓梯斜樑（側板）
    for i in range(0, 64):
        x = 66 - int(i * 0.6)
        y = BY1 - i
        if y < 24:
            break
        S.px(x, y, "w2"); S.px(x + 1, y, "w1"); S.px(x + 2, y, "w1")
    # 梯下暗處
    for y in range(26, BY1):
        x_edge = 66 - int((BY1 - y) * 0.6)
        S.hline(x_edge + 3, 68, y, "w1") if y > 70 else None
    # 扶手
    for i in range(0, 62):
        x = 64 - int(i * 0.6)
        y = BY1 - 12 - i
        if y < 14:
            break
        S.px(x, y, "w4"); S.px(x, y + 1, "w2")
        if i % 6 == 0:
            S.vline(x, y + 2, y + 11, "w3")
    S.selout(dark=-1, light=0)
    cv.paste(S)
    # 樓上開口（暗）
    cv.rect(BX0 + 3, BY0 + 4, 14, 8, "w0")
    cv.hline(BX0 + 3, BX0 + 16, BY0 + 12, "w2")
    # 梯下：一疊酒罈與麻袋
    for (x, y) in [(48, 76), (55, 77)]:
        cv.stamp(x, y, [".kkk.", "vvvvv", "lmmmd", "lmmdd", "lmmdd", ".mdd."], {"k": "k3", "v": "v2", "l": "w5", "m": "w4", "d": "w3"})
    cv.stamp(36, 78, ["..pp..", ".pppq.", "pppqqq", "ppqqqq", ".pqqq."], {"p": "p2", "q": "p1"})


def back_door(cv):
    """通往後廚的門：門框＋石青布簾。"""
    cv.rect(76, 34, 24, 50, "w1")
    cv.rect(74, 32, 28, 2, "w3"); cv.hline(74, 101, 32, "w4")
    cv.vline(74, 34, 83, "w4"); cv.vline(75, 34, 83, "w3"); cv.vline(100, 34, 83, "w2"); cv.vline(101, 34, 83, "w2")
    cv.rect(76, 34, 24, 34, "a2")
    for x in range(77, 100, 4):
        cv.vline(x, 35, 66, "a3")
    cv.vline(87, 36, 67, "a1"); cv.vline(88, 36, 67, "a1")
    cv.hline(76, 99, 34, "a3"); cv.hline(76, 99, 67, "a1")
    cv.rect(82, 44, 12, 9, "a3")  # 簾上補丁
    cv.rect(83, 45, 10, 7, "a4")
    cv.hline(83, 92, 51, "a3")


def counter(cv):
    """櫃台＋酒罈架＋水牌。"""
    # 酒架（後牆右段）
    for y in (30, 50):
        cv.rect(108, y + 9, 44, 2, "w4"); cv.hline(108, 151, y + 10, "w2")
    for (x, y) in [(110, 29), (117, 29), (124, 29), (131, 29), (138, 29), (145, 29),
                   (112, 49), (120, 49), (128, 49), (136, 49), (144, 49)]:
        big = y > 40
        if big:
            cv.stamp(x, y, [".kk..", "vvvv.", "lmmd.", "lmmdd", "lmmdd", ".mdd.", "....."],
                     {"k": "k3", "v": "v2", "l": "p2", "m": "p1", "d": "p0"})
        else:
            cv.stamp(x, y + 2, [".kk.", "lmmd", "lmmd", "lmdd", ".dd."],
                     {"k": "k3", "l": "w5", "m": "w4", "d": "w3"})
    # 水牌（櫃台上方掛一排小木牌，紅紙籤）
    for i, x in enumerate(range(110, 152, 7)):
        cv.vline(x + 2, 18, 19, "k3")
        cv.rect(x, 20, 5, 8, "w5"); cv.vline(x + 4, 20, 27, "w3"); cv.hline(x, x + 4, 27, "w3")
        cv.rect(x + 1, 21, 3, 1, "v3")
        cv.vline(x + 2, 23, 25, "w2")
    # 櫃台：台面＋正面
    C = Canvas(W, H)
    C.poly([(102, 64), (160, 64), (170, 70), (98, 70)], "w5")   # 台面（受光）
    C.hline(100, 166, 70, "w4")
    C.rect(98, 71, 72, 30, "w3")
    for x in range(100, 170, 12):
        C.rect(x, 74, 10, 22, "w4"); C.vline(x + 9, 74, 95, "w2"); C.hline(x, x + 9, 95, "w2")
        C.hline(x, x + 9, 74, "w5")
    C.rect(98, 99, 72, 2, "w1")
    C.selout(dark=-1, light=0)
    cv.paste(C)
    # 台上：算盤、帳本、酒壺、燭台
    cv.stamp(106, 62, ["kkkkkkkkkk", "kgkgkgkgkk", "kkkkkkkkkk", "kgkgkgkgkk", "kkkkkkkkkk"],
             {"k": "w1", "g": "p2"})
    cv.stamp(120, 64, ["pppppp", "qqqqqq"], {"p": "p3", "q": "p1"})
    cv.stamp(146, 59, [".k.", "kak", "aaa", "aab", ".b."], {"k": "k3", "a": "a4", "b": "a2"})
    cv.stamp(131, 59, ["..f..", "..c..", "..c..", ".kck.", "kkkkk"], {"f": "w2", "c": "p3", "k": "k3"})


CANDLES = [(133, 59), (59, 92), (160, 100)]   # 燭芯位置（夜晚點亮）
LANTERN = (88, 20)


def tables(cv):
    """前景兩張方桌、長凳；桌上碗筷、酒壺、燭台。"""
    T = Canvas(W, H)
    # 左桌（透視：桌面梯形）
    T.poly([(34, 96), (84, 96), (90, 104), (28, 104)], "w4")
    T.hline(34, 84, 96, "w5")
    T.rect(28, 104, 63, 3, "w3"); T.hline(28, 90, 106, "w2")
    for x in (30, 86):
        T.rect(x, 107, 3, 18, "w3"); T.vline(x, 107, 124, "w4")
    T.rect(36, 107, 2, 12, "w2"); T.rect(80, 107, 2, 12, "w2")
    # 長凳（桌前）
    T.rect(24, 120, 72, 3, "w4"); T.hline(24, 95, 120, "w5"); T.hline(24, 95, 122, "w2")
    for x in (27, 90):
        T.rect(x, 123, 2, 9, "w3")
    # 右桌（部分出畫）
    T.poly([(138, 104), (W + 10, 104), (W + 10, 113), (130, 113)], "w4")
    T.hline(138, W - 1, 104, "w5")
    T.rect(130, 113, 60, 3, "w3"); T.hline(130, W - 1, 115, "w2")
    T.rect(133, 116, 3, 20, "w3"); T.vline(133, 116, 135, "w4")
    T.selout(dark=-1, light=0)
    cv.paste(T)
    # 桌上器物
    cv.stamp(44, 96, [".pp.", "pqqp", ".qq."], {"p": "p4", "q": "p2"})          # 碗
    cv.stamp(48, 96, [".pp.", "pqqp", ".qq."], {"p": "p4", "q": "p2"})
    cv.stamp(68, 91, [".k.", "aaa", "aab", "abb", ".b."], {"k": "k3", "a": "p3", "b": "p1"})  # 白瓷酒壺
    cv.stamp(74, 98, ["pq", "qq"], {"p": "p4", "q": "p2"})
    cv.line(52, 99, 57, 97, "w1")  # 筷子
    cv.stamp(57, 92, ["..f..", "..c..", "..c..", ".kck.", "kkkkk"], {"f": "w2", "c": "p3", "k": "k3"})
    cv.stamp(158, 100, ["..f..", "..c..", "..c..", ".kck."], {"f": "w2", "c": "p3", "k": "k3"})
    cv.stamp(146, 101, [".pp.", "pqqp", ".qq."], {"p": "p4", "q": "p2"})


def left_window(cv):
    """左牆窗（透視平行四邊形）：白天透光、夜裡見深藍夜色。"""
    pts = [(6, 26), (18, 30), (18, 54), (6, 54)]
    cv.poly([(4, 23), (20, 28), (20, 57), (4, 58)], "w2")
    cv.poly(pts, "a5")
    for x in (9, 12, 15):
        cv.line(x, 26 + (x - 6) // 3, x, 54, "w2")
    cv.line(6, 40, 18, 42, "w2")
    cv.line(4, 58, 20, 57, "w4")


def lantern(cv, lit):
    x, y = LANTERN
    cv.vline(x + 2, BY0 + 4, y - 1, "k2")
    rows = [".ttt.", "hrrmd", "hrmmd", "rrmmd", "hrmmd", ".mmd.", ".ttt.", "..f.."]
    key = {"t": "k2", "r": "v3", "m": "v2", "d": "v1", "h": "v4", "f": "g2"}
    if lit:
        key = {"t": "k2", "r": "g3", "m": "v4", "d": "v3", "h": "g4", "f": "g3"}
    cv.stamp(x, y, rows, key)


def render(time):
    cv = Canvas(W, H)
    room(cv)
    floor = (cv.a == ci("k5")) | (cv.a == ci("k4")) | (cv.a == ci("k6"))
    left_window(cv)
    back_door(cv)
    stairs(cv)
    counter(cv)
    tables(cv)
    # 掛軸（樓梯上方空牆，水墨山水，無字）
    cv.stamp(52, 20, [
        "wwwwwwwwww",
        ".pppppppp.",
        ".pppppppp.",
        ".ppkpppppp",
        ".pkkkppqp.",
        ".kkkkkqqq.",
        ".kkqkkqqq.",
        ".pppppppp.",
        ".pppqqpppp",
        ".ppqqqqpp.",
        ".pqqqqqqq.",
        ".pppppppp.",
        ".pppppppp.",
        ".pppppppp.",
        ".pppppgpp.",
        ".pppppppp.",
        "wwwwwwwwww",
        "....k.....",
    ], {"w": "w1", "p": "p4", "k": "k3", "q": "k6", "g": "v3"})
    lantern(cv, False)
    if time == "day":
        # 窗光：自左牆窗斜落地面的光帶（抖色）
        shaft = mask_poly(W, H, [(18, 30), (18, 54), (70, 128), (96, 128)])
        shaft &= np.arange(H)[:, None] > BY1
        shaft &= floor & ((cv.a == ci("k5")) | (cv.a == ci("k4")) | (cv.a == ci("k6")))
        day = cv.copy()
        lit = day.copy().remap({"k5": "k6", "k4": "k5", "k6": "k7"})
        cv.a[shaft] = lit.a[shaft]
        edge = shaft & ~np.roll(shaft, 1, 1)
        cv.a[edge & bayer_mask(W, H, 0.5)] = day.a[edge & bayer_mask(W, H, 0.5)]
        return cv
    day = cv.copy()
    # 窗外夜色（先畫在 day 上，讓 LUT 照常處理）
    L = light_field(W, H, [(CANDLES[0][0], CANDLES[0][1] + 2, 30, 24, 1.0),
                           (CANDLES[1][0], CANDLES[1][1] + 4, 40, 30, 1.0),
                           (CANDLES[2][0], CANDLES[2][1] + 4, 30, 24, 1.0),
                           (LANTERN[0] + 2, LANTERN[1] + 6, 36, 30, 0.75),
                           (88, 80, 22, 10, 0.8)])
    apply_light(cv, day, L, LUT_INDOOR_NIGHT, spread=0.07)
    cv.poly([(6, 26), (18, 30), (18, 54), (6, 54)], "a1")
    for x in (9, 12, 15):
        cv.line(x, 26 + (x - 6) // 3, x, 54, "k1")
    cv.line(6, 40, 18, 42, "k1")
    cv.px(8, 31, "a4"); cv.px(14, 35, "k5")
    cv.rect(76, 76, 24, 8, "w2"); cv.hline(76, 99, 76, "g1"); cv.hline(76, 99, 75, "g0")
    cv.stamp(80, 77, ["..k...kk", ".kkk..kk", ".kkk.kkk"], {"k": "w0"})  # 灶間人影與罈
    lantern(cv, True)
    for (x, y) in CANDLES:
        cv.px(x, y - 1, "g4"); cv.px(x, y, "g3"); cv.px(x, y - 2, "p4")
    return cv


def main():
    for t in ("day", "night"):
        render(t).save(f"assets/bg/inn_interior_{t}.png")


if __name__ == "__main__":
    main()
