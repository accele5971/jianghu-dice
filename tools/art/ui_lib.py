#!/usr/bin/env python3
"""介面美術共用工具（ui_frames.py、ui_icons.py 使用）。

- 只用主調色盤 assets/palette/main48.json；像素只有完全不透明或完全透明。
- 以 ASCII 圖樣描繪小圖，自動加選擇性描邊（sel-out）：光源左上，
  朝左上的輪廓用相鄰填色的暗階，朝右下的輪廓用墨色最暗階。
- 固定亂數種子，重跑結果相同。
"""
import json
import os
import random

from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.path.join(ROOT, "assets", "ui")
PAL = json.load(open(os.path.join(ROOT, "assets", "palette", "main48.json")))
RAMPS = {k: [tuple(int(c[i:i + 2], 16) for i in (1, 3, 5)) + (255,) for c in v] for k, v in PAL["ramps"].items()}
CLEAR = (0, 0, 0, 0)


def P(ramp, i):
    """調色盤顏色：P("ink", 0) = 最暗墨色。"""
    r = RAMPS[ramp]
    return r[max(0, min(len(r) - 1, i))]


# 每個顏色在哪個色階第幾格（sel-out 找暗階用）
_INDEX = {}
for _k, _v in RAMPS.items():
    for _i, _c in enumerate(_v):
        _INDEX.setdefault(_c, (_k, _i))


def darker(c, steps=2):
    k, i = _INDEX.get(c, ("ink", 2))
    if k == "ink":
        return P("ink", max(0, i - steps))
    j = i - steps
    if j < 0:
        return P("ink", 1)
    return P(k, j)


# ASCII 圖樣字元 -> 顏色
KEY = {
    ".": None,
    "0": P("ink", 0), "1": P("ink", 1), "2": P("ink", 2), "3": P("ink", 3),
    "4": P("ink", 4), "5": P("ink", 5), "6": P("ink", 6), "7": P("ink", 7),
    "q": P("paper", 0), "Q": P("paper", 1), "p": P("paper", 2), "P": P("paper", 3), "w": P("paper", 4),
    "r": P("vermilion", 0), "R": P("vermilion", 1), "o": P("vermilion", 2), "O": P("vermilion", 3), "e": P("vermilion", 4),
    "a": P("azurite", 0), "b": P("azurite", 1), "B": P("azurite", 2), "c": P("azurite", 3), "C": P("azurite", 4), "d": P("azurite", 5),
    "y": P("gamboge", 0), "Y": P("gamboge", 1), "z": P("gamboge", 2), "Z": P("gamboge", 3), "x": P("gamboge", 4),
    "n": P("wood", 0), "N": P("wood", 1), "m": P("wood", 2), "M": P("wood", 3), "l": P("wood", 4), "L": P("wood", 5),
    "h": P("bamboo", 0), "H": P("bamboo", 1), "j": P("bamboo", 2), "J": P("bamboo", 3), "g": P("bamboo", 4),
    "s": P("skin", 0), "S": P("skin", 1), "t": P("skin", 2), "T": P("skin", 3), "u": P("skin", 4),
    "v": P("dusk", 0), "V": P("dusk", 1), "W": P("dusk", 2),
}


def from_ascii(rows, w=None, h=None, ox=0, oy=0):
    w = w or max(len(r) for r in rows)
    h = h or len(rows)
    im = Image.new("RGBA", (w, h), CLEAR)
    for y, row in enumerate(rows):
        for x, ch in enumerate(row):
            c = KEY.get(ch)
            if c is not None and 0 <= x + ox < w and 0 <= y + oy < h:
                im.putpixel((x + ox, y + oy), c)
    return im


def selout(im, top_left_dark=2):
    """在形狀外圍加一圈輪廓：左上朝光的一側用相鄰色的暗階，右下用最暗墨色。"""
    w, h = im.size
    src = im.copy()
    out = im.copy()
    for y in range(h):
        for x in range(w):
            if src.getpixel((x, y))[3] != 0:
                continue
            # 鄰居（四方向）中有沒有填色
            nb = {}
            for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                xx, yy = x + dx, y + dy
                if 0 <= xx < w and 0 <= yy < h and src.getpixel((xx, yy))[3] != 0:
                    nb[(dx, dy)] = src.getpixel((xx, yy))
            if not nb:
                continue
            # 形狀在右方或下方 -> 本像素在形狀的左上側（受光）
            if (1, 0) in nb or (0, 1) in nb:
                c = nb.get((0, 1)) or nb.get((1, 0))
                out.putpixel((x, y), darker(c, top_left_dark))
            else:
                out.putpixel((x, y), P("ink", 0))
    return out


def save(im, name, manifest=None, **meta):
    os.makedirs(OUT, exist_ok=True)
    path = os.path.join(OUT, name)
    im.save(path)
    if manifest is not None:
        entry = {"size": list(im.size)}
        entry.update(meta)
        manifest[name] = entry
    return path


def update_manifest(entries, section_doc=None):
    """合併寫入 assets/ui/manifest.json（多支腳本各自更新自己的條目）。"""
    path = os.path.join(OUT, "manifest.json")
    data = {}
    if os.path.exists(path):
        data = json.load(open(path))
    data.setdefault("_doc", "介面元件（tools/art/ui_*.py 產生）。九宮格 margin = [左, 上, 右, 下]；"
                    "tile = 中央與邊以平鋪方式延伸；content = 內容邊距；text = 建議文字色。")
    files = data.setdefault("files", {})
    files.update(entries)
    data["files"] = dict(sorted(files.items()))
    with open(path, "w") as f:
        json.dump(data, f, ensure_ascii=False, indent=1)
        f.write("\n")


def rng(seed):
    return random.Random(seed)


def hex_of(c):
    return "#%02x%02x%02x" % c[:3]
