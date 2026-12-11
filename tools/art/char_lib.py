#!/usr/bin/env python3
"""人物像素共用函式庫（立繪 64×96 與 32×32 小人共用）。

核心概念
--------
* 所有像素存成「材質 + 明度階」而非最終顏色：材質（material）是一條 6 階色階，
  由暗到亮 0..5，顏色全部取自主調色盤 assets/palette/main48.json。
  如此「換色」只是換材質，「加深一階」只是 level-1，與調色盤無關。
* Canvas 有三個陣列：mat（材質編號，-1＝透明）、lvl（明度階）、pid（部件編號，
  供描邊判斷「誰壓在誰上面」）。
* 部件以遮罩（numpy bool）描述：ASCII 圖、多邊形、橢圓都可轉成遮罩。
  shade() 依遮罩的距離場造出圓頂高度，求法線後與左上光源做 Lambert，
  再量化成色階（光源固定左上，不做枕頭式陰影）。
* selout() 做選擇性描邊：受光側（左上）描邊用本地色加深兩階，背光側（右下）用墨色。
* 全部函式沒有亂數；需要時用固定種子，重跑輸出完全相同。
"""
import json, os
import numpy as np
from PIL import Image, ImageDraw

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
_pal = json.load(open(os.path.join(ROOT, "assets/palette/main48.json")))
_SHORT = {"ink": "k", "paper": "p", "vermilion": "v", "azurite": "a", "gamboge": "g",
          "wood": "w", "bamboo": "b", "skin": "s", "dusk": "d"}
PAL = {}
for _name, _cols in _pal["ramps"].items():
    for _i, _c in enumerate(_cols):
        PAL[f"{_SHORT[_name]}{_i}"] = tuple(int(_c[j:j + 2], 16) for j in (1, 3, 5))

# ---------------------------------------------------------------- 材質（6 階，暗→亮）
MATS = {}
def mat(name, cols):
    assert len(cols) == 6, name
    for c in cols: assert c in PAL, (name, c)
    MATS[name] = cols
    return name

mat("ink",      ["k0", "k0", "k1", "k2", "k3", "k4"])   # 純墨色（描邊、眼線）
mat("skin",     ["s0", "s1", "s2", "s3", "s4", "p4"])   # 白皙／一般膚色，基準階 3
mat("skin_mid", ["w1", "s0", "s1", "s2", "s3", "s4"])   # 小麥膚色（基準階 3 = s2）
mat("skin_tan", ["w0", "w1", "s0", "s1", "s2", "s3"])   # 黝黑（基準階 3 = s1）
mat("hair_k",   ["k0", "k0", "k1", "k2", "k3", "k5"])   # 黑髮
mat("hair_kb",  ["k0", "k0", "a0", "k2", "a1", "a3"])   # 帶石青光澤的黑髮
mat("hair_w",   ["w0", "w0", "w1", "w2", "w3", "w4"])   # 棕髮
mat("hair_g",   ["k1", "k2", "k4", "k5", "k6", "k7"])   # 灰白髮
mat("hair_x",   ["k1", "k3", "k5", "k6", "k7", "p4"])   # 全白髮
mat("azure",    ["a0", "a0", "a1", "a2", "a3", "a4"])   # 石青布
mat("azure_d",  ["k0", "a0", "a0", "a1", "a2", "a3"])   # 深石青（舊袍）
mat("azure_l",  ["a1", "a2", "a3", "a4", "a5", "p4"])   # 淺石青
mat("gamb",     ["w1", "g0", "g1", "g2", "g3", "g4"])   # 藤黃
mat("hemp",     ["w1", "w2", "p0", "p1", "p2", "p3"])   # 粗麻本色
mat("hemp_d",   ["w0", "w1", "w2", "p0", "p1", "p2"])   # 舊粗布
mat("fleece",   ["w2", "p0", "p1", "p2", "p3", "p4"])   # 羊皮毛
mat("leather",  ["w0", "w1", "w2", "w3", "w4", "w5"])   # 皮革／木
mat("leath_d",  ["k0", "w0", "w1", "w2", "w3", "w4"])   # 深皮革
mat("verm",     ["v0", "v0", "v1", "v2", "v3", "v4"])   # 朱紅
mat("verm_d",   ["k0", "v0", "v0", "v1", "v2", "v3"])   # 暗紅
mat("ochre",    ["w0", "w1", "w2", "v1", "w3", "w4"])   # 赭石（裴九娘）
mat("bamboo",   ["b0", "b0", "b1", "b2", "b3", "b4"])   # 竹青
mat("cloth_k",  ["k0", "k1", "k2", "k3", "k4", "k5"])   # 墨灰布
mat("cloth_kd", ["k0", "k0", "k1", "k2", "k3", "k4"])   # 黑布
mat("white",    ["k4", "k5", "k6", "k7", "p3", "p4"])   # 白衣（冷灰陰影）
mat("steel",    ["k1", "k2", "k4", "k5", "k7", "p4"])   # 鋼
mat("iron",     ["k0", "k1", "k2", "k3", "k5", "k6"])   # 鐵（暗）
mat("brass",    ["w1", "g0", "g1", "g2", "g3", "g4"])   # 銅／金
mat("dusk",     ["k0", "d0", "d0", "d1", "d2", "k6"])   # 暮紫
mat("paper",    ["p0", "p1", "p2", "p3", "p4", "p4"])
mat("white_eye",["k5", "k6", "k7", "p3", "p4", "p4"])   # 眼白
mat("blush",    ["v1", "v2", "v3", "v4", "v4", "s4"])   # 紅暈（v3/v4 一帶）
MAT_ID = {n: i for i, n in enumerate(MATS)}
MAT_NAME = list(MATS)
_COLOR_TABLE = np.array([[PAL[c] for c in MATS[n]] for n in MAT_NAME], dtype=np.uint8)


# ---------------------------------------------------------------- 遮罩工具
def ascii_mask(rows, chars, w=None, h=None, ox=0, oy=0):
    """ASCII 圖 → 遮罩；chars 為算在遮罩內的字元集合。"""
    if isinstance(rows, str):
        rows = [r for r in rows.strip("\n").split("\n")]
    W = w or max(len(r) for r in rows) + ox
    H = h or len(rows) + oy
    m = np.zeros((H, W), bool)
    for y, r in enumerate(rows):
        for x, ch in enumerate(r):
            if ch in chars and 0 <= y + oy < H and 0 <= x + ox < W:
                m[y + oy, x + ox] = True
    return m


def poly_mask(w, h, pts):
    im = Image.new("1", (w, h), 0)
    ImageDraw.Draw(im).polygon([tuple(p) for p in pts], fill=1, outline=1)
    return np.array(im, bool)


def ellipse_mask(w, h, box):
    im = Image.new("1", (w, h), 0)
    ImageDraw.Draw(im).ellipse(box, fill=1, outline=1)
    return np.array(im, bool)


def rect_mask(w, h, x0, y0, x1, y1):
    m = np.zeros((h, w), bool)
    m[max(0, y0):max(0, y1 + 1), max(0, x0):max(0, x1 + 1)] = True
    return m


def line_mask(w, h, pts, width=1):
    im = Image.new("1", (w, h), 0)
    ImageDraw.Draw(im).line([tuple(p) for p in pts], fill=1, width=width)
    return np.array(im, bool)


def shift(m, dx, dy):
    """遮罩平移，超出邊界補 False。"""
    out = np.zeros_like(m)
    H, W = m.shape
    xs0, xs1 = max(0, -dx), min(W, W - dx)
    ys0, ys1 = max(0, -dy), min(H, H - dy)
    out[ys0 + dy:ys1 + dy, xs0 + dx:xs1 + dx] = m[ys0:ys1, xs0:xs1]
    return out


def clean(m, min_nb=2):
    """去掉孤立像素與單點突刺（四鄰中在遮罩內的少於 min_nb 個）。"""
    m = m.copy()
    for _ in range(2):
        nb = (shift(m, 1, 0).astype(int) + shift(m, -1, 0) + shift(m, 0, 1) + shift(m, 0, -1))
        m &= ~(nb < min_nb)
    return m


def dist(m):
    """遮罩內每點到邊界的距離（3-4 倒角距離 /3）。"""
    H, W = m.shape
    INF = 10 ** 6
    d = np.where(m, INF, 0).astype(np.int64)
    pad = np.zeros((H + 2, W + 2), np.int64)
    pad[1:-1, 1:-1] = d
    for y in range(1, H + 1):
        for x in range(1, W + 1):
            if pad[y, x]:
                pad[y, x] = min(pad[y, x], pad[y, x - 1] + 3, pad[y - 1, x] + 3,
                                pad[y - 1, x - 1] + 4, pad[y - 1, x + 1] + 4)
    for y in range(H, 0, -1):
        for x in range(W, 0, -1):
            if pad[y, x]:
                pad[y, x] = min(pad[y, x], pad[y, x + 1] + 3, pad[y + 1, x] + 3,
                                pad[y + 1, x + 1] + 4, pad[y + 1, x - 1] + 4)
    return pad[1:-1, 1:-1] / 3.0


LIGHT = np.array([-0.62, -0.78, 0.75])   # 左上偏前方
LIGHT = LIGHT / np.linalg.norm(LIGHT)
BAYER = np.array([[0, 2], [3, 1]]) / 4.0


def light_field(m, radius=4.0, light=None, flat=False):
    """以遮罩距離場造圓頂，回傳每點受光值（約 -1..1）。"""
    L = LIGHT if light is None else np.asarray(light, float) / np.linalg.norm(light)
    d = dist(m)
    t = np.clip(d / radius, 0, 1)
    h = np.sqrt(np.clip(1 - (1 - t) ** 2, 0, 1)) * radius * (0.5 if flat else 1.0)
    gy, gx = np.gradient(h)
    n = np.stack([-gx, -gy, np.ones_like(h)], -1)
    n /= np.linalg.norm(n, axis=-1, keepdims=True)
    return (n @ L)


# ---------------------------------------------------------------- 畫布
class Canvas:
    def __init__(self, w, h):
        self.w, self.h = w, h
        self.mat = np.full((h, w), -1, np.int16)
        self.lvl = np.zeros((h, w), np.int16)
        self.pid = np.zeros((h, w), np.int16)   # 0 = 無
        self.parts = {}                          # 名稱 → pid
        self.flags = {}                          # pid → dict（例：不描邊）

    # -- 基本
    def _pid(self, part):
        if part is None:
            return 0
        if part not in self.parts:
            self.parts[part] = len(self.parts) + 1
        return self.parts[part]

    def opaque(self):
        return self.mat >= 0

    def part_mask(self, *names):
        m = np.zeros((self.h, self.w), bool)
        for n in names:
            if n in self.parts:
                m |= self.pid == self.parts[n]
        return m

    def fill(self, m, material, level=3, part=None, under=False):
        """以單一明度填滿遮罩。under=True 時只填目前透明處。"""
        m = m[:self.h, :self.w]
        if under:
            m = m & ~self.opaque()
        self.mat[m] = MAT_ID[material]
        self.lvl[m] = level
        if part is not None or not under:
            self.pid[m] = self._pid(part)

    def put(self, x, y, material, level, part=None):
        if 0 <= x < self.w and 0 <= y < self.h:
            self.mat[y, x] = MAT_ID[material]
            self.lvl[y, x] = level
            if part is not None:
                self.pid[y, x] = self._pid(part)

    def shade(self, m, material, part=None, base=3, radius=4.0, bands=(-0.05, 0.38, 0.72, 0.93),
              light=None, dither=False, flat=False, under=False, lo=None, hi=None):
        """依左上光源著色。bands 為四個門檻：低於 bands[0] → base-2，
        bands[0]..[1] → base-1，[1]..[2] → base，[2]..[3] → base+1，以上 → base+2。"""
        m = m[:self.h, :self.w]
        if under:
            m = m & ~self.opaque()
        if not m.any():
            return
        I = light_field(m, radius, light, flat)
        if dither:
            yy, xx = np.mgrid[0:self.h, 0:self.w]
            I = I + (BAYER[yy % 2, xx % 2] - 0.375) * 0.10
        lv = np.full(m.shape, base - 2)
        for i, t in enumerate(bands):
            lv = np.where(I > t, base - 1 + i, lv)
        lo = 0 if lo is None else lo
        hi = 5 if hi is None else hi
        lv = np.clip(lv, lo, hi)
        self.mat[m] = MAT_ID[material]
        self.lvl[m] = lv[m]
        self.pid[m] = self._pid(part)

    def stamp(self, art, x0, y0, key, part=None):
        """ASCII 貼圖。key: 字元 → (材質, 階) 或 None（透明擦除）；未列出的字元略過。"""
        if isinstance(art, str):
            art = art.strip("\n").split("\n")
        for y, row in enumerate(art):
            for x, ch in enumerate(row):
                if ch in key:
                    X, Y = x0 + x, y0 + y
                    if not (0 <= X < self.w and 0 <= Y < self.h):
                        continue
                    v = key[ch]
                    if v is None:
                        self.mat[Y, X] = -1
                        self.pid[Y, X] = 0
                    else:
                        self.put(X, Y, v[0], v[1], part)

    def sheen(self, parts, box, width=2, n=1, left_only=True, step=0):
        """髮絲光澤環：在 parts 上、box 橢圓的內緣帶（寬 width）提亮 n 階。
        step>0 時每 step 欄斷開一格，做出一束束的高光。"""
        m = self.part_mask(*parts)
        x0, y0, x1, y1 = box
        cx, cy = (x0 + x1) / 2, (y0 + y1) / 2
        rx, ry = (x1 - x0) / 2, (y1 - y0) / 2
        yy, xx = np.mgrid[0:self.h, 0:self.w]
        r = np.sqrt(((xx - cx) / rx) ** 2 + ((yy - cy) / ry) ** 2)
        band = (r <= 1) & (r > 1 - width / ry) & (yy < cy)
        if left_only:
            band &= xx < cx + rx * 0.35
        if step:
            band &= (xx % step) != 0
        self.lighten(m & band, n)

    def darken(self, m, n=1, floor=0):
        m = m[:self.h, :self.w] & self.opaque()
        self.lvl[m] = np.maximum(self.lvl[m] - n, floor)

    def lighten(self, m, n=1):
        m = m[:self.h, :self.w] & self.opaque()
        self.lvl[m] = np.minimum(self.lvl[m] + n, 5)

    def cast(self, target, caster, dx=1, dy=1, n=1, floor=1):
        """caster 部件在 target 部件上投影：target ∩ shift(caster) 加深 n 階。"""
        t = self.part_mask(*target) if isinstance(target, (list, tuple)) else target
        c = self.part_mask(*caster) if isinstance(caster, (list, tuple)) else caster
        self.darken(t & shift(c, dx, dy) & ~c, n, floor)

    def seam(self, front, back, n=2, floor=0, sides="all"):
        """部件交界線：back 部件緊鄰 front 的像素加深（內描邊）。"""
        f = self.part_mask(*front) if isinstance(front, (list, tuple)) else front
        b = self.part_mask(*back) if isinstance(back, (list, tuple)) else back
        if sides == "all":
            near = shift(f, 1, 0) | shift(f, -1, 0) | shift(f, 0, 1) | shift(f, 0, -1)
        else:
            near = np.zeros_like(f)
            for s in sides:
                near |= shift(f, *{"r": (1, 0), "l": (-1, 0), "d": (0, 1), "u": (0, -1)}[s])
        self.darken(b & near & ~f, n, floor)

    # -- 選擇性描邊
    def selout(self, ink_level=0, lit_drop=2, skip_bottom=False, exclude=(), thick_shadow=False, skip_left=False):
        """在剪影內側一圈描邊：外側朝右／下（背光）→ 墨色；朝左／上（受光）→ 本地色加深。"""
        op = self.opaque()
        H, W = op.shape
        ex = np.zeros_like(op)
        for n in exclude:
            ex |= self.part_mask(n)
        out = ~op
        if skip_bottom:
            # 圖片底邊視為延伸，不描
            pass
        right = shift(out, -1, 0); right[:, W - 1] = True
        left = shift(out, 1, 0); left[:, 0] = not skip_left
        down = shift(out, 0, -1)
        up = shift(out, 0, 1); up[0, :] = True
        if not skip_bottom:
            down[H - 1, :] = True
        edge = op & (right | left | down | up) & ~ex
        score = right.astype(int) + down - left - up
        shadow = edge & (score > 0)
        # 純水平／垂直邊：右、下為暗；其餘受光
        lit = edge & ~shadow
        self.mat[shadow] = MAT_ID["ink"]
        self.lvl[shadow] = ink_level
        self.lvl[lit] = np.maximum(self.lvl[lit] - lit_drop, 0)
        # 受光側若本地色已是最暗，也換墨色以免糊掉
        return edge

    # -- 輸出
    def rgba(self):
        img = np.zeros((self.h, self.w, 4), np.uint8)
        op = self.opaque()
        cols = _COLOR_TABLE[np.clip(self.mat, 0, None), np.clip(self.lvl, 0, 5)]
        img[..., :3] = cols
        img[..., 3] = np.where(op, 255, 0)
        img[~op, :3] = 0
        return Image.fromarray(img, "RGBA")

    def save(self, path):
        os.makedirs(os.path.dirname(path), exist_ok=True)
        self.rgba().save(path)

    def copy(self):
        c = Canvas(self.w, self.h)
        c.mat, c.lvl, c.pid = self.mat.copy(), self.lvl.copy(), self.pid.copy()
        c.parts = dict(self.parts)
        return c

    def mirror(self):
        c = self.copy()
        c.mat, c.lvl, c.pid = self.mat[:, ::-1].copy(), self.lvl[:, ::-1].copy(), self.pid[:, ::-1].copy()
        return c

    def blit(self, other, x0, y0):
        """把另一張畫布（透明處略過）貼上。"""
        for y in range(other.h):
            for x in range(other.w):
                if other.mat[y, x] >= 0:
                    X, Y = x0 + x, y0 + y
                    if 0 <= X < self.w and 0 <= Y < self.h:
                        self.mat[Y, X] = other.mat[y, x]
                        self.lvl[Y, X] = other.lvl[y, x]


def upscale(img, k):
    return img.resize((img.width * k, img.height * k), Image.NEAREST)


def preview(imgs, path, k=4, cols=None, bg=(233, 220, 191), gap=2):
    """多張圖並排放大存檔，方便以 Read 檢視。"""
    imgs = [i if isinstance(i, Image.Image) else i.rgba() for i in imgs]
    cols = cols or len(imgs)
    rows = (len(imgs) + cols - 1) // cols
    cw = max(i.width for i in imgs); ch = max(i.height for i in imgs)
    sheet = Image.new("RGBA", (cols * (cw + gap) + gap, rows * (ch + gap) + gap), bg + (255,))
    for n, im in enumerate(imgs):
        x = gap + (n % cols) * (cw + gap); y = gap + (n // cols) * (ch + gap)
        sheet.alpha_composite(im, (x, y))
    sheet = upscale(sheet, k)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    sheet.save(path)
    return sheet


# ---------------------------------------------------------------- 延遲著色的圖層組（小人用）
class Figure:
    """先記錄「完整遮罩 + 材質」的圖層，翻轉／旋轉／平移後才著色，
    確保鏡像或倒地時光源仍在左上。圖層依加入順序由後往前疊。

    add(mask, material, part, **shade_kw)：自動著色圖層（shade 的參數）。
    add_fixed(mask, material, level, part)：固定明度（五官、高光、刻意的線）。
    """
    def __init__(self, w, h):
        self.w, self.h = w, h
        self.layers = []

    def add(self, mask, material, part, **kw):
        if mask is None or not mask.any():
            return
        self.layers.append(("auto", mask.copy(), material, part, kw))

    def add_fixed(self, mask, material, level, part):
        if mask is None or not mask.any():
            return
        self.layers.append(("fixed", mask.copy(), material, part, level))

    def stamp(self, art, x0, y0, key, part="feat"):
        """ASCII → 固定圖層。key: 字元 → (材質, 階)。"""
        if isinstance(art, str):
            art = art.strip("\n").split("\n")
        groups = {}
        for y, row in enumerate(art):
            for x, ch in enumerate(row):
                if ch in key and 0 <= x0 + x < self.w and 0 <= y0 + y < self.h:
                    groups.setdefault(key[ch], []).append((x0 + x, y0 + y))
        for (m, lv), pts in groups.items():
            mk = np.zeros((self.h, self.w), bool)
            for x, y in pts:
                mk[y, x] = True
            self.add_fixed(mk, m, lv, part)

    def _map(self, fn):
        out = Figure(self.w, self.h)
        for L in self.layers:
            out.layers.append((L[0], fn(L[1])) + L[2:])
        return out

    def mirror(self):
        return self._map(lambda m: m[:, ::-1].copy())

    def rot90(self, k=1):
        """逆時針轉 k 次（需為方形畫布）。"""
        return self._map(lambda m: np.rot90(m, k).copy())

    def shift(self, dx, dy):
        return self._map(lambda m: shift(m, dx, dy))

    def render(self, cast=(), seams=(), selout=True):
        cv = Canvas(self.w, self.h)
        for kind, m, material, part, arg in self.layers:
            if kind == "auto":
                cv.shade(m, material, part=part, **arg)
            else:
                cv.fill(m, material, arg, part)
        for target, caster, dx, dy in cast:
            cv.cast(target, caster, dx, dy, 1, floor=1)
        for front, back in seams:
            cv.seam(front, back, 1, 1)
        if selout:
            cv.selout()
        return cv
