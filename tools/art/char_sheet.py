#!/usr/bin/env python3
"""人物素材總覽圖（2 倍）：立繪、小人 sprite sheet、cut-in → docs/dev/art_char_sheet.png
用法：python3 tools/art/char_sheet.py（先跑 char_portraits / char_sprites / char_cutins）"""
import os, sys, json
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from char_lib import ROOT, PAL
from PIL import Image, ImageDraw

BG = PAL["p3"] + (255,)
SPR_BG = PAL["p1"] + (255,)
K = 2


def load(p):
    return Image.open(p).convert("RGBA")


def main():
    pdir = os.path.join(ROOT, "assets/portraits")
    sdir = os.path.join(ROOT, "assets/sprites")
    cdir = os.path.join(ROOT, "assets/cutin")
    pm = json.load(open(os.path.join(pdir, "manifest.json")))
    blocks = []
    # 立繪：每角色一列
    for ch, exprs in pm["characters"].items():
        row = [load(os.path.join(pdir, f"{ch}_{e}.png")) for e in exprs]
        strip = Image.new("RGBA", (len(row) * 66, 98), BG)
        for i, im in enumerate(row):
            strip.alpha_composite(im, (1 + i * 66, 1))
        blocks.append(strip)
    # 小人：sheet 並排（每張 128×320），底色加深以看清透明區
    sm = json.load(open(os.path.join(sdir, "manifest.json")))
    ids = list(sm["sprites"])
    per = 5
    for start in range(0, len(ids), per):
        group = ids[start:start + per]
        strip = Image.new("RGBA", (len(group) * 132, 324), BG)
        for i, sid in enumerate(group):
            im = load(os.path.join(sdir, f"{sid}.png"))
            back = Image.new("RGBA", im.size, SPR_BG)
            back.alpha_composite(im)
            strip.alpha_composite(back, (2 + i * 132, 2))
        blocks.append(strip)
    # cut-in
    if os.path.isdir(cdir):
        cuts = sorted(f for f in os.listdir(cdir) if f.endswith(".png"))
        strip = Image.new("RGBA", (2 * 124, ((len(cuts) + 1) // 2) * 52), BG)
        for i, f in enumerate(cuts):
            back = Image.new("RGBA", (120, 48), PAL["k2"] + (255,))
            back.alpha_composite(load(os.path.join(cdir, f)))
            strip.alpha_composite(back, (2 + (i % 2) * 124, 2 + (i // 2) * 52))
        blocks.append(strip)
    Wd = max(b.width for b in blocks) + 8
    Ht = sum(b.height + 6 for b in blocks) + 4
    sheet = Image.new("RGBA", (Wd, Ht), BG)
    y = 4
    for b in blocks:
        sheet.alpha_composite(b, (4, y))
        y += b.height + 6
    sheet = sheet.resize((sheet.width * K, sheet.height * K), Image.NEAREST)
    out = os.path.join(ROOT, "docs/dev/art_char_sheet.png")
    sheet.convert("RGB").save(out)
    print(out, sheet.size)


if __name__ == "__main__":
    main()
