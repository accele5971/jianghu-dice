#!/usr/bin/env python3
"""場景美術共用工具（背景、事件插圖、動態圖層）。

畫布以「調色盤索引」儲存（numpy int16，-1 = 透明），所以：
- 任何像素都必定是主調色盤 48 色之一；
- 季節／晝夜色調表（LUT）就是「索引 → 索引」的查表，可整張重映射；
- 選擇性描邊（sel-out）、陰影、受光都用「同色階往亮／暗移幾格」完成。

顏色簡寫：k=ink 墨、p=paper 宣紙、v=vermilion 朱紅、a=azurite 石青、g=gamboge 藤黃、
w=wood 木、b=bamboo 竹、s=skin 膚、d=dusk 暮；後接色階序號，例如 'k3'、'p4'、'a1'。
"""
import json, os, random
import numpy as np
from PIL import Image, ImageDraw

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
SCRATCH = os.environ.get("BG_PREVIEW_DIR", "")

_pal = json.load(open(os.path.join(ROOT, "assets/palette/main48.json")))
_SHORT = {"ink": "k", "paper": "p", "vermilion": "v", "azurite": "a", "gamboge": "g",
          "wood": "w", "bamboo": "b", "skin": "s", "dusk": "d"}
NAMES, RGB, RAMP_OF, STEP_OF, RAMPS = [], [], [], [], {}
for ramp, cols in _pal["ramps"].items():
    s = _SHORT[ramp]
    RAMPS[s] = []
    for i, c in enumerate(cols):
        RAMPS[s].append(len(NAMES))
        NAMES.append(f"{s}{i}")
        RGB.append(tuple(int(c[j:j + 2], 16) for j in (1, 3, 5)))
        RAMP_OF.append(s)
        STEP_OF.append(i)
IDX = {n: i for i, n in enumerate(NAMES)}
RGB_ARR = np.array(RGB, dtype=np.uint8)
T = -1  # 透明

BAYER4 = np.array([[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]])


def ci(c):
    """顏色名或索引 → 索引。"""
    if c is None:
        return T
    if isinstance(c, (int, np.integer)):
        return int(c)
    return IDX[c]


def shade(c, d):
    """同色階移動 d 格（正 = 變亮），超出則夾在端點。"""
    i = ci(c)
    if i < 0:
        return i
    r = RAMPS[RAMP_OF[i]]
    j = max(0, min(len(r) - 1, STEP_OF[i] + d))
    return r[j]


class Canvas:
    def __init__(self, w, h, fill=None):
        self.w, self.h = w, h
        self.a = np.full((h, w), ci(fill), dtype=np.int16)

    # ---- 基本 ----
    def copy(self):
        c = Canvas(self.w, self.h)
        c.a = self.a.copy()
        return c

    def inb(self, x, y):
        return 0 <= x < self.w and 0 <= y < self.h

    def px(self, x, y, c):
        if self.inb(x, y):
            self.a[y, x] = ci(c)

    def get(self, x, y):
        return int(self.a[y, x]) if self.inb(x, y) else T

    def rect(self, x, y, w, h, c):
        x0, y0, x1, y1 = max(0, x), max(0, y), min(self.w, x + w), min(self.h, y + h)
        if x1 > x0 and y1 > y0:
            self.a[y0:y1, x0:x1] = ci(c)

    def hline(self, x0, x1, y, c):
        if x0 > x1:
            x0, x1 = x1, x0
        self.rect(x0, y, x1 - x0 + 1, 1, c)

    def vline(self, x, y0, y1, c):
        if y0 > y1:
            y0, y1 = y1, y0
        self.rect(x, y0, 1, y1 - y0 + 1, c)

    def line(self, x0, y0, x1, y1, c):
        for x, y in line_pts(x0, y0, x1, y1):
            self.px(x, y, c)

    def fill(self, mask, c):
        self.a[mask] = ci(c)

    def poly(self, pts, c):
        self.fill(mask_poly(self.w, self.h, pts), c)

    def ellipse(self, x0, y0, x1, y1, c):
        self.fill(mask_ellipse(self.w, self.h, x0, y0, x1, y1), c)

    def mask(self):
        return self.a >= 0

    def dither(self, mask, c_lo, c_hi, t, offset=(0, 0)):
        """在 mask 內以 Bayer 4×4 有序抖色：t=0 全 c_lo，t=1 全 c_hi。"""
        yy, xx = np.mgrid[0:self.h, 0:self.w]
        th = BAYER4[(yy + offset[1]) % 4, (xx + offset[0]) % 4]
        hi = th < t * 16
        self.a[mask & hi] = ci(c_hi)
        self.a[mask & ~hi] = ci(c_lo)

    def vgrad(self, y0, y1, stops, levels=(0, .25, .5, .75), x0=0, x1=None, mask=None, solid=0.4):
        """垂直漸層：stops 為顏色序列，相鄰兩色間以少數幾階有序抖色過渡（不做連續雜訊）。"""
        x1 = self.w if x1 is None else x1
        n = len(stops) - 1
        H = max(1, y1 - y0)
        for y in range(y0, y1):
            if not 0 <= y < self.h:
                continue
            f = (y - y0) / H * n
            k = min(n - 1, int(f))
            t = f - k
            # 量化到 levels，形成乾淨的抖色帶
            t = max(0.0, (t - solid) / (1 - solid))  # 每段前 solid 比例保持純色，只在交界抖色
            q = max(l for l in levels if l <= t + 1e-9)
            for x in range(max(0, x0), min(self.w, x1)):
                if mask is not None and not mask[y, x]:
                    continue
                hi = BAYER4[y % 4, x % 4] < q * 16
                self.a[y, x] = ci(stops[k + 1]) if hi else ci(stops[k])

    def paste(self, other, dx=0, dy=0):
        H, W = other.a.shape
        for_y0, for_x0 = max(0, dy), max(0, dx)
        y1, x1 = min(self.h, dy + H), min(self.w, dx + W)
        if y1 <= for_y0 or x1 <= for_x0:
            return
        src = other.a[for_y0 - dy:y1 - dy, for_x0 - dx:x1 - dx]
        dst = self.a[for_y0:y1, for_x0:x1]
        m = src >= 0
        dst[m] = src[m]

    def stamp(self, x, y, rows, key, flip=False):
        """以字元圖蓋印：rows 為字串列表，key 為 {字元: 顏色}，'.' 或空白為透明。"""
        for j, row in enumerate(rows):
            if flip:
                row = row[::-1]
            for i, ch in enumerate(row):
                if ch in ". " or ch not in key:
                    continue
                self.px(x + i, y + j, key[ch])

    def remap(self, lut, mask=None):
        """以 LUT（{舊名: 新名}）重映射；mask 限定範圍。"""
        table = np.arange(len(NAMES), dtype=np.int16)
        for k, v in lut.items():
            table[ci(k)] = ci(v)
        out = self.a.copy()
        m = self.a >= 0
        if mask is not None:
            m &= mask
        out[m] = table[self.a[m]]
        self.a = out
        return self

    def shift(self, mask, d):
        """mask 內每個像素沿自身色階移動 d 格。"""
        ys, xs = np.nonzero(mask & (self.a >= 0))
        for y, x in zip(ys, xs):
            self.a[y, x] = shade(int(self.a[y, x]), d)

    # ---- 描邊 ----
    def selout(self, mask=None, dark=-2, light=1, light_side=True, only_outer=False):
        """選擇性描邊：在物件邊界內側一圈，背光側（右、下）壓暗 dark 格，
        受光側（左、上）提亮 light 格（light=0 則不動）。光源在左上。"""
        m = self.mask() if mask is None else mask
        out = self.a.copy()
        H, W = m.shape
        pad = np.pad(m, 1, constant_values=False)
        up = ~pad[0:H, 1:W + 1]
        dn = ~pad[2:H + 2, 1:W + 1]
        lf = ~pad[1:H + 1, 0:W]
        rt = ~pad[1:H + 1, 2:W + 2]
        dk = m & (dn | rt)
        lt = m & (up | lf) & ~dk
        for (yy, xx) in zip(*np.nonzero(dk)):
            out[yy, xx] = shade(int(self.a[yy, xx]), dark)
        if light_side and light:
            for (yy, xx) in zip(*np.nonzero(lt)):
                out[yy, xx] = shade(int(self.a[yy, xx]), light)
        self.a = out

    def outline_outer(self, c, mask=None, sides="all"):
        """在物件外側描一圈（用於少數需要硬邊分離背景處）。"""
        m = self.mask() if mask is None else mask
        H, W = m.shape
        pad = np.pad(m, 1, constant_values=False)
        ring = (pad[0:H, 1:W + 1] | pad[2:H + 2, 1:W + 1] | pad[1:H + 1, 0:W] | pad[1:H + 1, 2:W + 2]) & ~m
        self.a[ring] = ci(c)

    # ---- 輸出 ----
    def to_image(self):
        h, w = self.a.shape
        rgba = np.zeros((h, w, 4), dtype=np.uint8)
        m = self.a >= 0
        rgba[m, :3] = RGB_ARR[self.a[m]]
        rgba[m, 3] = 255
        return Image.fromarray(rgba, "RGBA")

    def save(self, path, preview=4):
        full = path if os.path.isabs(path) else os.path.join(ROOT, path)
        os.makedirs(os.path.dirname(full), exist_ok=True)
        im = self.to_image()
        im.save(full)
        if SCRATCH and preview:
            os.makedirs(SCRATCH, exist_ok=True)
            bg = Image.new("RGBA", im.size, (255, 0, 255, 255))
            bg.alpha_composite(im)
            bg.resize((im.width * preview, im.height * preview), Image.NEAREST).save(
                os.path.join(SCRATCH, os.path.basename(path)))
        return full

    def colors_used(self):
        return sorted({NAMES[i] for i in np.unique(self.a) if i >= 0})


# ---- 遮罩工具 ----
def mask_poly(w, h, pts):
    im = Image.new("L", (w, h), 0)
    ImageDraw.Draw(im).polygon([tuple(p) for p in pts], fill=1, outline=1)
    return np.array(im, dtype=bool)


def mask_ellipse(w, h, x0, y0, x1, y1):
    im = Image.new("L", (w, h), 0)
    ImageDraw.Draw(im).ellipse([x0, y0, x1, y1], fill=1, outline=1)
    return np.array(im, dtype=bool)


def mask_cols(w, h, top, bot):
    """逐欄遮罩：top[x]、bot[x] 為該欄的上下界（含）。"""
    yy = np.arange(h)[:, None]
    t = np.array(top)[None, :]
    b = np.array(bot)[None, :]
    return (yy >= t) & (yy <= b)


def radial(w, h, cx, cy, rx, ry=None):
    """回傳每像素到 (cx,cy) 的橢圓正規化距離（1 = 邊界）。"""
    ry = rx if ry is None else ry
    yy, xx = np.mgrid[0:h, 0:w]
    return np.sqrt(((xx - cx) / rx) ** 2 + ((yy - cy) / ry) ** 2)


def bayer_mask(w, h, t, offset=(0, 0)):
    yy, xx = np.mgrid[0:h, 0:w]
    return BAYER4[(yy + offset[1]) % 4, (xx + offset[0]) % 4] < t * 16


def line_pts(x0, y0, x1, y1):
    pts = []
    dx, dy = abs(x1 - x0), -abs(y1 - y0)
    sx, sy = (1 if x0 < x1 else -1), (1 if y0 < y1 else -1)
    err = dx + dy
    while True:
        pts.append((x0, y0))
        if x0 == x1 and y0 == y1:
            break
        e2 = 2 * err
        if e2 >= dy:
            err += dy
            x0 += sx
        if e2 <= dx:
            err += dx
            y0 += sy
    return pts


def ridge(w, base, rng, amp, freq_list, seed_shift=0):
    """產生山脊線高度（逐欄），以幾個正弦疊加再量化，避免雜訊鋸齒。"""
    xs = np.arange(w)
    y = np.full(w, float(base))
    for (a, f, ph) in freq_list:
        y -= a * amp * np.sin(xs * f + ph + seed_shift)
    return np.round(y).astype(int)


def smooth_steps(ys, max_step=2):
    """限制相鄰欄高度差，讓山脊階梯整齊（像素藝術的乾淨斜線）。"""
    ys = list(ys)
    for i in range(1, len(ys)):
        d = ys[i] - ys[i - 1]
        if abs(d) > max_step:
            ys[i] = ys[i - 1] + max_step * (1 if d > 0 else -1)
    return ys


def contact_sheet(paths, out, scale=2, cols=3, pad=6, bg="k1", label_h=0):
    ims = [Image.open(p).convert("RGBA") for p in paths]
    cw = max(i.width for i in ims) * scale
    rows = []
    row = []
    for im in ims:
        row.append(im)
        if len(row) == cols:
            rows.append(row)
            row = []
    if row:
        rows.append(row)
    heights = [max(i.height for i in r) * scale for r in rows]
    W = cols * cw + (cols + 1) * pad
    H = sum(heights) + (len(rows) + 1) * pad
    sheet = Image.new("RGBA", (W, H), RGB[ci(bg)] + (255,))
    y = pad
    for r, hh in zip(rows, heights):
        x = pad
        for im in r:
            big = im.resize((im.width * scale, im.height * scale), Image.NEAREST)
            sheet.alpha_composite(big, (x, y))
            x += cw + pad
        y += hh + pad
    sheet.save(out)


# =====================================================================
# 場景元件：山、屋頂、樹、燈。皆以「白天中性色」繪製，再由 LUT 轉季節／晝夜。
# =====================================================================
def mountain(cv, px, py, base, wl, wr, lit, mid, shd, snow=None, snow_cols=("p4", "k7", "a5"),
             seed=0, jag=1, drift=0.45, creases=2, concave=1.25):
    """一座山：左坡受光、右坡背光，以一條自峰頂往右下飄移的稜線分界。
    snow = 山頂積雪深度（像素），雪線下緣參差並沿稜溝下垂。回傳此山遮罩。"""
    rnd = random.Random(seed)
    W, H = cv.w, cv.h
    xs = range(px - wl, px + wr + 1)
    top = {}
    off = 0
    for x in xs:
        if x <= px:
            t = (x - (px - wl)) / max(1, wl)
            y = base + (py - base) * (t ** concave)
        else:
            t = (x - px) / max(1, wr)
            y = base + (py - base) * ((1 - t) ** concave)
        if abs(x - px) > 2 and rnd.random() < 0.35:
            off = max(-jag, min(jag, off + rnd.choice((-1, 1))))
        top[x] = int(round(y)) + (off if abs(x - px) > 2 else 0)
    top[px] = py
    m = np.zeros((H, W), bool)
    for x, y in top.items():
        if 0 <= x < W:
            m[max(0, y):max(0, min(H, base + 1)), x] = True
    # 分光稜線
    split = {}
    sx = float(px)
    for y in range(py, base + 1):
        split[y] = int(round(sx))
        sx += drift + rnd.choice((-0.35, 0, 0.35))
    ys, xs_ = np.nonzero(m)
    for y, x in zip(ys, xs_):
        s = split.get(y, px)
        if x < s - 3:
            cv.a[y, x] = ci(lit)
        elif x < s:
            cv.a[y, x] = ci(mid)
        else:
            cv.a[y, x] = ci(shd)
    # 受光坡上的溝紋（往左下）
    for c in range(creases):
        cx0 = px - 2 - c * max(3, wl // (creases + 1)) - rnd.randint(0, 2)
        y0 = top.get(cx0, py) + 1
        x, y = cx0, y0
        for _ in range(rnd.randint(4, 9)):
            if 0 <= x < W and 0 <= y < H and m[y, x] and cv.a[y, x] == ci(lit):
                cv.a[y, x] = ci(mid)
            y += 1
            if rnd.random() < 0.5:
                x -= 1
    if snow:
        sl, ss, sd = snow_cols
        for x, y0 in top.items():
            if not 0 <= x < W:
                continue
            depth = snow - int(abs(x - px) * 0.18) + rnd.choice((0, 0, 1, -1))
            # 稜溝處雪下垂
            if abs(x - split.get(y0 + 2, px)) <= 1:
                depth += 3
            for y in range(y0, min(base, y0 + max(0, depth))):
                if 0 <= y < H and m[y, x]:
                    s = split.get(y, px)
                    cv.a[y, x] = ci(sl if x < s - 1 else (sd if x > s else ss))
    return m


def hip_roof_cols(x0, x1, y_ridge, y_eave, inset, upturn=3, turn_len=8):
    """歇山／廡殿頂正立面：回傳 {x: (top, bottom)}。簷口兩端起翹，垂脊內凹。"""
    cols = {}
    def yb(x):
        d = min(x - x0, x1 - x)
        u = 0
        if d < turn_len:
            u = upturn * ((turn_len - d) / turn_len) ** 2
        return int(round(y_eave - u))
    rl, rr = x0 + inset, x1 - inset
    for x in range(x0, x1 + 1):
        b = yb(x)
        if rl <= x <= rr:
            t = y_ridge
        else:
            if x < rl:
                tt = (rl - x) / max(1, inset)
            else:
                tt = (x - rr) / max(1, inset)
            corner = yb(x0) - 1
            t = int(round(y_ridge + (corner - y_ridge) * (1 - (1 - tt) ** 2)))
        cols[x] = (min(t, b), b)
    return cols


def draw_tile_roof(cv, cols, tile=("k4", "k3", "k2"), ridge_cols=("k4", "k2", "k1"), eave_cap="k5",
                   under="k1", ridge_h=2, period=3, broken=(), finials=True):
    """在 cols 範圍鋪筒瓦：每 period 欄一道瓦壟（亮、中、暗），簷口一排瓦當、下緣一道陰影；
    頂部屋脊 ridge_h 像素。broken = 缺瓦的 (x, y) 位置（破舊客棧用）。"""
    lit, mid, dk = tile
    xs = sorted(cols)
    x0 = xs[0]
    for x in xs:
        t, b = cols[x]
        ph = (x - x0) % period
        c = (lit, mid, dk)[ph] if period == 3 else (lit, dk)[ph % 2]
        for y in range(t, b + 1):
            cv.px(x, y, c)
        # 瓦壟中間每 4 像素一道橫向瓦縫
        for y in range(t + 2, b - 1):
            if (y - t) % 4 == 0 and ph == 0:
                cv.px(x, y, mid)
        # 瓦當
        cv.px(x, b - 1, eave_cap if ph == 0 else (mid if ph == 1 else dk))
        cv.px(x, b, under)
    # 屋脊與垂脊：沿頂緣描一道
    rl_, rd_, rk_ = ridge_cols
    for x in xs:
        t, b = cols[x]
        for k in range(ridge_h):
            cv.px(x, t - ridge_h + k, rl_ if k == 0 else rd_)
        cv.px(x, t, rk_ if (x % 2 == 0) else rd_)
    # 垂脊（斜段）多加一像素厚
    prev = None
    for x in xs:
        t, b = cols[x]
        if prev is not None and t != prev:
            cv.px(x, t + 1, rd_)
        prev = t
    for (bx, by) in broken:
        cv.px(bx, by, under)
        cv.px(bx + 1, by, under)
        cv.px(bx, by + 1, under)
    if finials:
        # 鴟吻（簡化成往內捲的脊端）
        ts = [cols[x][0] for x in xs]
        ytop = min(ts) - ridge_h
        lx = min(x for x in xs if cols[x][0] == min(ts))
        rx = max(x for x in xs if cols[x][0] == min(ts))
        for (fx, fl) in ((lx, False), (rx, True)):
            cv.stamp(fx - (0 if not fl else 3), ytop - 3, ["k.k.", "kkk.", ".kk."] if not fl else [".k.k", ".kkk", ".kk."],
                     {"k": rd_})
            cv.px(fx + (1 if not fl else -1), ytop - 3, rl_)


def bare_tree(cv, x, y, h, seed=0, trunk=("w2", "w1", "w3"), twig="w1", spread=1.0, depth=5, lean=0.0):
    """冬日枯樹：遞迴分枝，主幹 2–3 像素、末梢 1 像素。回傳枝梢座標（供積雪、葉片用）。"""
    rnd = random.Random(seed)
    tips = []
    import math
    def branch(x0, y0, ang, length, d, thick):
        x1 = x0 + math.cos(ang) * length
        y1 = y0 - math.sin(ang) * length
        pts = line_pts(int(round(x0)), int(round(y0)), int(round(x1)), int(round(y1)))
        for (px_, py_) in pts:
            if thick >= 3:
                cv.px(px_ - 1, py_, trunk[2])
                cv.px(px_, py_, trunk[0])
                cv.px(px_ + 1, py_, trunk[1])
            elif thick == 2:
                cv.px(px_, py_, trunk[0])
                cv.px(px_ + 1, py_, trunk[1])
            else:
                cv.px(px_, py_, twig)
        if d == 0 or length < 2:
            tips.append((int(round(x1)), int(round(y1))))
            return
        n = 2 if d > 1 else rnd.choice((1, 2))
        for i in range(n):
            da = (0.35 + rnd.random() * 0.45) * spread * (1 if i == 0 else -1) * rnd.choice((1, 1, -1))
            branch(x1, y1, ang + da, length * (0.62 + rnd.random() * 0.18), d - 1, max(1, thick - 1))
    branch(x, y, math.pi / 2 + lean, h, depth, 3)
    return tips


def light_pool(w, h, cx, cy, rx, ry, ring=2):
    """燈光範圍：回傳 (內圈遮罩, 外圈抖色遮罩)。外圈寬 ring 像素，以 50% 棋盤格與夜色交錯。"""
    r = radial(w, h, cx, cy, rx, ry)
    inner = r <= 1 - ring / max(rx, ry)
    outer = (r > 1 - ring / max(rx, ry)) & (r <= 1)
    yy, xx = np.mgrid[0:h, 0:w]
    outer &= ((xx + yy) % 2 == 0)
    return inner, outer


# =====================================================================
# 色調表（LUT）：作者以「白天中性色」繪製，夜晚與季節以索引查表重映射。
# 這些表同時匯出到 assets/bg/luts.json，介面可用調色盤置換著色器在執行期套用。
# =====================================================================
LUT_NIGHT = {
    "k0": "k0", "k1": "k0", "k2": "k1", "k3": "k1", "k4": "k2", "k5": "k3", "k6": "k4", "k7": "a3",
    "p0": "k1", "p1": "k2", "p2": "k3", "p3": "a3", "p4": "a4",
    "v0": "k0", "v1": "v0", "v2": "v1", "v3": "v1", "v4": "v2",
    "a0": "k0", "a1": "a0", "a2": "a1", "a3": "a2", "a4": "a3", "a5": "a4",
    "g0": "w0", "g1": "w1", "g2": "w2", "g3": "d1", "g4": "d2",
    "w0": "k0", "w1": "k0", "w2": "w0", "w3": "w1", "w4": "d0", "w5": "d1",
    "b0": "k0", "b1": "a0", "b2": "b0", "b3": "b1", "b4": "b2",
    "s0": "w0", "s1": "w1", "s2": "d0", "s3": "d1", "s4": "d2",
    "d0": "k1", "d1": "d0", "d2": "d1",
}
# 燈下（夜間燈籠、窗光照到的範圍）：白天色 → 暖色
LUT_LAMP = {
    "k0": "k0", "k1": "w0", "k2": "w1", "k3": "w1", "k4": "w2", "k5": "w3", "k6": "w4", "k7": "p1",
    "p0": "w3", "p1": "w4", "p2": "p1", "p3": "p2", "p4": "p3",
    "v0": "v0", "v1": "v1", "v2": "v2", "v3": "v3", "v4": "v4",
    "a0": "k0", "a1": "w0", "a2": "w1", "a3": "w2", "a4": "w3", "a5": "p1",
    "g0": "w1", "g1": "g0", "g2": "g1", "g3": "g2", "g4": "g3",
    "w0": "k0", "w1": "w0", "w2": "w1", "w3": "w2", "w4": "w3", "w5": "w4",
    "b0": "k0", "b1": "w0", "b2": "w1", "b3": "g0", "b4": "g1",
    "s0": "w1", "s1": "w2", "s2": "s1", "s3": "s2", "s4": "s3",
    "d0": "w0", "d1": "w1", "d2": "w2",
}
# 室內夜晚（燭火照不到處）：偏暖的暗部，比 LUT_NIGHT 少藍
LUT_INDOOR_NIGHT = {
    "k0": "k0", "k1": "k0", "k2": "k0", "k3": "k1", "k4": "k1", "k5": "k2", "k6": "k3", "k7": "k4",
    "p0": "w1", "p1": "d0", "p2": "d1", "p3": "d1", "p4": "d2",
    "v0": "k0", "v1": "v0", "v2": "v0", "v3": "v1", "v4": "v2",
    "a0": "k0", "a1": "a0", "a2": "a0", "a3": "a1", "a4": "a1", "a5": "a2",
    "g0": "w0", "g1": "w1", "g2": "w2", "g3": "w2", "g4": "w3",
    "w0": "k0", "w1": "k0", "w2": "w0", "w3": "w1", "w4": "w1", "w5": "w2",
    "b0": "k0", "b1": "k0", "b2": "b0", "b3": "b0", "b4": "b1",
    "s0": "w0", "s1": "w1", "s2": "w1", "s3": "w2", "s4": "w3",
    "d0": "k0", "d1": "d0", "d2": "d1",
}
# 季節白天色調（只列有變動的色；其餘不變）
LUT_SEASON_DAY = {
    "winter": {"p2": "p3", "w5": "p1", "b4": "k6", "b3": "k5", "b2": "k4"},
    "spring": {},
    "summer": {"k7": "p3", "k6": "p1", "b2": "b3", "b1": "b2"},
    "autumn": {"b4": "g3", "b3": "g2", "b2": "w3", "b1": "w2", "k7": "p2", "a5": "k7"},
}
# 季節夜晚：先套季節白天表，再套 LUT_NIGHT，最後套以下微調
LUT_SEASON_NIGHT = {
    "winter": {},
    "spring": {"a4": "a3", "a3": "a2"},
    "summer": {"k3": "d1", "k2": "d0", "a3": "d1"},
    "autumn": {"k3": "d0"},
}


def compose_lut(*luts):
    """依序套用多張表，回傳合成後的單一表（48 色全列）。"""
    out = {}
    for n in NAMES:
        c = n
        for l in luts:
            c = l.get(c, c)
        out[n] = c
    return out


# 燈下外圈（半亮）：燈下 LUT 再往暗一格
LUT_LAMP_DIM = {k: NAMES[shade(v, -1)] for k, v in LUT_LAMP.items()}


def light_field(w, h, sources):
    """sources = [(cx, cy, rx, ry, strength)]；回傳每像素亮度 0..1（取最大值）。"""
    L = np.zeros((h, w))
    for (cx, cy, rx, ry, s) in sources:
        r = radial(w, h, cx, cy, rx, ry)
        L = np.maximum(L, np.clip(1 - r, 0, 1) * s)
    return L


def apply_light(cv, day, L, ambient_lut, zones=((0.42, LUT_LAMP), (0.16, LUT_LAMP_DIM)), spread=0.10):
    """依亮度場 L 分區重映射：L 高於門檻用對應 LUT，否則用 ambient_lut。
    分區交界以 Bayer 4×4 有序抖色過渡（寬度約 spread），不畫硬邊圓圈。"""
    yy, xx = np.mgrid[0:cv.h, 0:cv.w]
    jitter = (BAYER4[yy % 4, xx % 4] - 7.5) / 16 * spread * 2
    Lj = L + jitter
    out = day.copy().remap(ambient_lut).a
    done = np.zeros_like(L, bool)
    for th, lut in zones:
        m = (Lj > th) & ~done & (day.a >= 0)
        out[m] = day.copy().remap(lut).a[m]
        done |= m
    cv.a = out
    return cv
