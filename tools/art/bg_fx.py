#!/usr/bin/env python3
"""動態圖層：assets/fx/<name>_<n>.png（透明背景）。

- snow_far_<0-3>、snow_near_<0-3>：180×140 可上下左右無縫拼接的雪片圖層；逐格只做左右飄擺，
  下落由介面捲動貼圖完成（速度見 manifest 的 scroll，單位 px/秒，原生解析度）。遠層小而慢、近層大而快。
- leaves_<0-3>：180×140 落葉圖層，同上；逐格葉片翻轉。
- candle_<0-3>：3×6 燭火；lantern_<0-3>：5×8 燈籠（亮度閃爍），蓋在背景上對應位置（manifest 的 anchors）。
- slash_<0-2>：32×24 劍光殘影（過招出招時疊在角色前）。
"""
import random, math, sys, os
import numpy as np
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from bg_lib import *

W, H = 180, 140
SWAY = [0, 1, 1, 0]          # 四格左右擺動（像素）
SWAY_B = [0, 0, -1, -1]


def wrap_px(cv, x, y, c):
    cv.px(x % cv.w, y % cv.h, c)


def snow():
    rnd = random.Random(11)
    far = [(rnd.randrange(W), rnd.randrange(H), rnd.random() < 0.5, rnd.choice(["p4", "k7", "a5"])) for _ in range(90)]
    near = [(rnd.randrange(W), rnd.randrange(H), rnd.random() < 0.5) for _ in range(26)]
    for n in range(4):
        cv = Canvas(W, H)
        for (x, y, ph, c) in far:
            dx = (SWAY if ph else SWAY_B)[n]
            wrap_px(cv, x + dx, y, c)
        cv.save(f"assets/fx/snow_far_{n}.png")
        cv = Canvas(W, H)
        for (x, y, ph) in near:
            dx = (SWAY if ph else SWAY_B)[(n + 1) % 4]
            wrap_px(cv, x + dx, y, "p4")
            wrap_px(cv, x + dx + 1, y, "p4")
            wrap_px(cv, x + dx, y + 1, "p4")
            wrap_px(cv, x + dx + 1, y + 1, "a5")  # 右下背光
        cv.save(f"assets/fx/snow_near_{n}.png")


LEAF_SHAPES = [
    ["ab", "bc"],      # 正面
    ["abb"],           # 側翻
    ["a", "b", "c"],   # 直立
    ["bba"],           # 反面
]


def leaves():
    rnd = random.Random(12)
    items = [(rnd.randrange(W), rnd.randrange(H), rnd.randrange(4),
              rnd.choice([("g4", "g3", "g2"), ("g3", "g2", "w3"), ("v4", "v3", "v2"), ("w5", "w4", "w3")]))
             for _ in range(16)]
    for n in range(4):
        cv = Canvas(W, H)
        for (x, y, ph, cols) in items:
            shape = LEAF_SHAPES[(n + ph) % 4]
            dx = [0, 1, 2, 1][(n + ph) % 4]
            for j, row in enumerate(shape):
                for i, ch in enumerate(row):
                    wrap_px(cv, x + dx + i, y + j, cols["abc".index(ch)])
        cv.save(f"assets/fx/leaves_{n}.png", preview=8)


def candle():
    frames = [
        ["..a..", ".aba.", ".bcb.", ".bcb.", "..b..", "..k.."],
        [".a...", ".ab..", ".bcb.", ".bcb.", "..b..", "..k.."],
        ["..a..", "..ba.", ".bcb.", ".bcb.", "..b..", "..k.."],
        [".....", "..a..", ".aba.", ".bcb.", "..b..", "..k.."],
    ]
    for n, f in enumerate(frames):
        cv = Canvas(5, 6)
        cv.stamp(0, 0, f, {"a": "v4", "b": "g3", "c": "p4", "k": "k2"})
        cv.save(f"assets/fx/candle_{n}.png", preview=12)


def lantern():
    lit = [
        {"t": "k2", "r": "g3", "m": "v4", "d": "v3", "h": "g4", "f": "g3"},
        {"t": "k2", "r": "g4", "m": "g3", "d": "v4", "h": "p4", "f": "g4"},
        {"t": "k2", "r": "g3", "m": "v4", "d": "v3", "h": "g4", "f": "g2"},
        {"t": "k2", "r": "g3", "m": "v3", "d": "v2", "h": "g3", "f": "g3"},
    ]
    rows = [".ttt.", "hrrmd", "hrmmd", "rrmmd", "hrmmd", ".mmd.", ".ttt.", "..f.."]
    for n, key in enumerate(lit):
        cv = Canvas(5, 8)
        cv.stamp(0, 0, rows, key)
        cv.save(f"assets/fx/lantern_{n}.png", preview=12)


def slash():
    """劍光：自左下往右上的弧，三格：起、滿、殘影。"""
    for n in range(3):
        cv = Canvas(32, 24)
        for i in range(40):
            t = i / 39
            ang = math.pi * (1.05 - 0.75 * t)
            x = 16 + math.cos(ang) * 14
            y = 22 - math.sin(ang) * 18
            if n == 0 and t > 0.55:
                continue
            if n == 2 and t < 0.45:
                continue
            core = "p4" if n < 2 else "a5"
            cv.px(int(round(x)), int(round(y)), core)
            cv.px(int(round(x)) - 1, int(round(y)) + 1, "a5" if n < 2 else "a4")
            if n == 1 and 0.2 < t < 0.8:
                cv.px(int(round(x)) - 2, int(round(y)) + 2, "a4")
        cv.save(f"assets/fx/slash_{n}.png", preview=8)


def main():
    snow(); leaves(); candle(); lantern(); slash()


if __name__ == "__main__":
    main()
