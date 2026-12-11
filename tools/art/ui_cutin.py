#!/usr/bin/env python3
"""招式 Cut-in 共用素材（03_武學系統「招式 Cut-in 演出」、art_contract「招式 Cut-in」）-> assets/ui/
  cutin_band_<0-3>.png   180×56  斜向水墨帶刷入 4 格（第 3 格為完整帶）
  cutin_speed_<0-2>.png  180×56  速度線 3 格（透明底）
  cutin_ink_<0-3>.png    180×56  墨點飛濺 4 格（透明底）
  seal_<gang|rou|kuai|ke|yuanman>.png  16×16  朱印（朱底白文；圓滿為圓印＋「滿」字，圓形即「圓」）
  dim_checker.png        2×2    壓暗用的棋盤抖色（墨色＋透明），不產生色盤外的半透明色
用法：python3 tools/art/ui_cutin.py
"""
import math
import os

from PIL import Image, ImageDraw, ImageFont

from ui_lib import P, CLEAR, ROOT, save, update_manifest, rng

W, H = 180, 56
M = {}
FONT = os.path.join(ROOT, "assets", "fonts", "Cubic_11.ttf")


def band_mask(progress, seed=5):
    """水墨帶的形狀：上緣由左下往右上微斜，左端收筆、右端（刷入前緣）為斜切的筆鋒。
    progress 0..1 = 前緣走到畫面寬度的比例。回傳 {(x,y): 濃淡 0..3}。"""
    r = rng(seed)
    front = int(progress * (W + 24)) - 12
    cells = {}
    # 每一列的起訖：上下緣微斜（斜向的帶）
    for y in range(H):
        t = y / (H - 1)
        # 筆鋒：前緣隨列斜切（上方較前）
        row_front = front - int(t * 18)
        row_start = 2 + int(abs(t - 0.5) * 10) + r.randrange(0, 3)
        for x in range(max(0, row_start), min(W, row_front)):
            # 上下緣的斜度：y 範圍隨 x 往上移
            top = 6 - int(x * 5 / W) + (1 if (x // 7) % 3 == 0 else 0)
            bot = H - 2 - int(x * 5 / W) - (1 if (x // 11) % 4 == 0 else 0)
            if y < top or y > bot:
                continue
            cells[(x, y)] = 0
    # 飛白：沿筆勢的長條淡墨／露白
    r2 = rng(seed + 1)
    streaks = []
    for _ in range(22):
        sy = r2.randrange(4, H - 4)
        sx = r2.randrange(0, W)
        ln = r2.randrange(10, 50)
        tone = r2.choice([1, 1, 2, 3])
        streaks.append((sx, sy, ln, tone))
    for sx, sy, ln, tone in streaks:
        for k in range(ln):
            p = (sx + k, sy - k // 18)
            if p in cells:
                cells[p] = tone
    # 上下緣附近多露白
    for (x, y) in list(cells):
        if (x, y - 2) not in cells or (x, y + 2) not in cells:
            if r2.random() < 0.35:
                cells[(x, y)] = 2
    return cells


def bands():
    tones = [P("ink", 1), P("ink", 2), P("ink", 3), P("paper", 1)]
    for n, prog in enumerate((0.3, 0.6, 0.88, 1.2)):
        im = Image.new("RGBA", (W, H), CLEAR)
        cells = band_mask(prog)
        for (x, y), tone in cells.items():
            im.putpixel((x, y), tones[tone])
        # 外緣暈染：帶外 1–2 px 的棋盤抖色淡墨（水墨滲開）
        for (x, y) in list(cells):
            for dy in (-2, -1, 1, 2):
                p = (x, y + dy)
                if p not in cells and 0 <= p[1] < H and (p[0] + p[1]) % 2 == 0 and im.getpixel(p)[3] == 0:
                    im.putpixel(p, P("ink", 3) if abs(dy) == 1 else P("ink", 4))
        # 左端收筆的散鋒：幾縷細絲往左拖出
        r3 = rng(9 + n)
        for _ in range(7):
            y0 = r3.randrange(10, H - 10)
            xs = min((xx for (xx, yy) in cells if yy == y0), default=None)
            if xs is None:
                continue
            for k in range(1, r3.randrange(3, 9)):
                if xs - k >= 0 and k % 3 != 2:
                    im.putpixel((xs - k, y0), P("ink", 2))
        # 帶上緣一道細朱線（武俠的紅），下緣淡墨
        for x in range(W):
            top = min((yy for (xx, yy) in cells if xx == x), default=None)
            if top is not None and (x // 3) % 5 != 0:
                im.putpixel((x, top), P("vermilion", 2))
        save(im, "cutin_band_%d.png" % n, M, fps=24, note="刷入 4 格，最後一格為停留畫面")


def speed_lines():
    for n in range(3):
        r = rng(100 + n)
        im = Image.new("RGBA", (W, H), CLEAR)
        for _ in range(16):
            y = r.randrange(6, H - 6)
            x = r.randrange(-40, W)
            ln = r.randrange(16, 60)
            c = r.choice([P("paper", 4), P("paper", 3), P("ink", 6)])
            for k in range(ln):
                if 0 <= x + k < W:
                    # 線頭較淡（尾端用淡色）
                    im.putpixel((x + k, y), c if k > ln // 4 else P("ink", 5))
        save(im, "cutin_speed_%d.png" % n, M, fps=12)


def ink_splash():
    r = rng(200)
    drops = []
    for _ in range(26):
        ox = r.randrange(20, W - 20)
        oy = r.randrange(10, H - 10)
        ang = r.uniform(-0.5, 0.5) + (math.pi if r.random() < 0.3 else 0.0)
        sp = r.uniform(4, 10)
        size = r.choice([1, 1, 2, 2, 3])
        drops.append((ox, oy, ang, sp, size))
    for n in range(4):
        im = Image.new("RGBA", (W, H), CLEAR)
        d = ImageDraw.Draw(im)
        for ox, oy, ang, sp, size in drops:
            x = int(ox + math.cos(ang) * sp * n)
            y = int(oy + math.sin(ang) * sp * n * 0.5)
            s = max(1, size - (1 if n == 3 else 0))
            c = P("ink", 0) if size >= 2 else P("ink", 1)
            if s == 1:
                if 0 <= x < W and 0 <= y < H:
                    im.putpixel((x, y), c)
            else:
                d.rectangle([x, y, x + s - 1, y + s - 1], fill=c)
                if s >= 3:  # 圓一點的墨滴：去掉角
                    for (cx, cy) in ((x, y), (x + s - 1, y), (x, y + s - 1), (x + s - 1, y + s - 1)):
                        if 0 <= cx < W and 0 <= cy < H:
                            im.putpixel((cx, cy), CLEAR)
            # 拖尾
            if n > 0 and size >= 2:
                tx = int(x - math.cos(ang) * 3)
                ty = int(y - math.sin(ang) * 1.5)
                if 0 <= tx < W and 0 <= ty < H:
                    im.putpixel((tx, ty), P("ink", 2))
        save(im, "cutin_ink_%d.png" % n, M, fps=12)


def glyph(ch):
    """以 Cubic 11（12 px，不反鋸齒）取得字形點陣。"""
    font = ImageFont.truetype(FONT, 12)
    im = Image.new("1", (14, 14), 0)
    d = ImageDraw.Draw(im)
    d.fontmode = "1"
    d.text((1, 0), ch, font=font, fill=1)
    pts = {(x, y) for y in range(14) for x in range(14) if im.getpixel((x, y))}
    if not pts:
        return set()
    minx = min(x for x, _ in pts)
    miny = min(y for _, y in pts)
    maxx = max(x for x, _ in pts)
    maxy = max(y for _, y in pts)
    return {(x - minx, y - miny) for x, y in pts}, maxx - minx + 1, maxy - miny + 1


def seal(name, ch, round_shape=False, seed=0):
    r = rng(300 + seed)
    im = Image.new("RGBA", (16, 16), CLEAR)
    face = P("vermilion", 2)
    for y in range(16):
        for x in range(16):
            inside = True
            if round_shape:
                inside = (x - 7.5) ** 2 + (y - 7.5) ** 2 <= 7.9 ** 2
            elif (x in (0, 15)) and (y in (0, 15)):
                inside = False
            if not inside:
                continue
            c = face
            if x == 0 or y == 0 or (round_shape and (x - 7.5) + (y - 7.5) < -8.5):
                c = P("vermilion", 3)
            if x == 15 or y == 15 or (round_shape and (x - 7.5) + (y - 7.5) > 8.5):
                c = P("vermilion", 1)
            if r.random() < 0.06:
                c = P("vermilion", 1)
            im.putpixel((x, y), c)
    # 邊緣缺口（印泥不勻）
    for _ in range(4):
        x, y = r.choice([(r.randrange(16), 0), (r.randrange(16), 15), (0, r.randrange(16)), (15, r.randrange(16))])
        im.putpixel((x, y), CLEAR)
    pts, gw, gh = glyph(ch)
    ox = (16 - gw) // 2
    oy = (16 - gh) // 2
    for (x, y) in pts:
        c = P("paper", 4) if r.random() > 0.08 else P("paper", 2)
        im.putpixel((ox + x, oy + y), c)
    save(im, "seal_%s.png" % name, M, glyph=ch)


def dim():
    im = Image.new("RGBA", (2, 2), CLEAR)
    im.putpixel((0, 0), P("ink", 0))
    im.putpixel((1, 1), P("ink", 0))
    save(im, "dim_checker.png", M, tile=True, note="棋盤抖色壓暗（50%）")


if __name__ == "__main__":
    bands()
    speed_lines()
    ink_splash()
    seal("gang", "剛", seed=1)
    seal("rou", "柔", seed=2)
    seal("kuai", "快", seed=3)
    seal("ke", "剋", seed=4)
    seal("yuanman", "滿", round_shape=True, seed=5)
    dim()
    update_manifest(M)
    print("ui_cutin: %d files" % len(M))
