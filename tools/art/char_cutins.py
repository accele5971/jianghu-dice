#!/usr/bin/env python3
"""招式 Cut-in 角色特寫（120×48，面向右，透明底；對手版由介面水平翻轉）。

用法：python3 tools/art/char_cutins.py [id ...] [--preview 目錄]
輸出：assets/cutin/<id>.png 與 manifest.json

構圖：左 2/3 是 3/4 側臉的眼神特寫（額、眉、雙眼、鼻樑，上下裁切），
右 1/3 是兵器（拳、劍、雙刀）斜切入畫；頭髮與邊緣用乾筆（飛白）收尾，
配合介面的水墨帶。光源仍在左上；只用主調色盤。
"""
import os, sys, json, math
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from char_lib import *

W, H = 120, 48
OUT = os.path.join(ROOT, "assets/cutin")


def drybrush(cv, m, material, level, step=3, phase=0, part="hair", rows=True):
    """乾筆飛白：在遮罩內以斜向細紋提亮，紋路在邊緣斷開。"""
    yy, xx = np.mgrid[0:H, 0:W]
    stripes = ((xx // 2 + yy * 2 + phase) % (step * 2) == 0) if rows else ((xx + yy + phase) % step == 0)
    d = dist(m)
    sel = m & stripes & (d > 1.2)
    cv.fill(sel, material, level, part)


def ragged_edge(m, side="left", depth=6, seed=1):
    """把遮罩某側的邊緣做成筆刷收尾（固定種子的鋸齒）。"""
    rng = np.random.RandomState(seed)
    m = m.copy()
    if side == "left":
        xs0 = m.argmax(axis=1)
        for y in range(H):
            if m[y].any():
                cut = int(rng.randint(0, depth))
                m[y, xs0[y]:xs0[y] + cut] = False
    elif side == "bottom":
        for x in range(W):
            col = np.nonzero(m[:, x])[0]
            if len(col):
                cut = int(rng.randint(0, depth))
                if cut:
                    m[col[-1] - cut + 1:col[-1] + 1, x] = False
    return m


# --------------------------------------------------------------- 眼睛（近眼 18×9，遠眼 12×8）
# k 墨  K 墨灰  w 眼白  W 眼白陰影  i 虹膜暗  I 虹膜亮（角色代表色）  p 瞳孔  h 高光  s 眼瞼皮膚影
EYE_NEAR_FIERCE = """
....kkkkkkkkkkk...
..kkkkkkkkkkkkkkk.
.kkWWWiiiiiWWWkkk.
kkWwwiipphiiwwWk..
.kwwwiIpppiiwww...
..wwwiIIiiIiwww...
...sswiIIIiws.....
.....ssssssss.....
"""
EYE_FAR_FIERCE = """
.kkkkkkkkkk.
kkWWiiiiWkkk
.WwiippiwWk.
.wwiIhpiww..
..wwiIIiw...
...ssssss...
"""
EYE_NEAR_YOUNG = """
....kkkkkkkkkk....
..kkkkkkkkkkkkkk..
.kkWWiiiiiiWWWkk..
kkWwiiipphiiwwWk..
.kwwiIpppppiiww...
.kwwiIpppppIiww...
..wwwiIIIIIiww....
...ssswiiiws......
......ssss........
"""
EYE_FAR_YOUNG = """
..kkkkkkkk..
.kkkkkkkkkk.
kkWiiiiiWkk.
.wiippphwk..
.wiIpppIw...
.wwiIIIiw...
..sssss.....
"""


def eye_key(iris, accent, skin):
    return {"k": ("ink", 0), "K": ("ink", 3), "w": ("white_eye", 4), "W": ("white_eye", 2),
            "i": (iris, 1), "I": (accent[0], accent[1]), "p": ("ink", 0), "h": ("white_eye", 5),
            "s": (skin, 2)}


def face_base(cv, skin, hair, hair_shape, iris="leath_d", accent=("gamb", 3), young=False,
              brow="fierce", hair2=None, top=None):
    """3/4 側臉特寫：臉、頭髮、眉、雙眼。回傳臉遮罩。"""
    top = top or [(0, 0), (70, 0)]
    face = poly_mask(W, H, top + [(73, 8), (70, 16), (72, 24), (77, 31), (82, 39), (82, 43), (78, 45),
                                  (75, 45), (74, 48), (0, 48)])
    cv.shade(face, skin, part="face", radius=12, bands=(-0.3, 0.2, 0.6, 0.9))
    # 遠側臉頰轉暗、眼下陰影
    far = poly_mask(W, H, [(63, 30), (72, 24), (76, 31), (75, 48), (61, 48)])
    yy, xx = np.mgrid[0:H, 0:W]
    edge = far & ~shift(far, 2, 0)
    cv.darken(far & face & ~(edge & ((xx + yy) % 2 == 0)), 1, 1)
    cv.fill(line_mask(W, H, [(31, 33), (41, 33)], 1) & face, skin, 2, "face")
    cv.fill(line_mask(W, H, [(61, 31), (66, 31)], 1) & face, skin, 1, "face")
    # 鼻：受光鼻樑、鼻尖高光、鼻下陰影、鼻孔
    cv.fill(line_mask(W, H, [(66, 22), (73, 32), (77, 39)], 1) & face, skin, 4, "face")
    cv.fill(line_mask(W, H, [(68, 22), (75, 32), (79, 39)], 1) & face, skin, 3, "face")
    cv.put(78, 40, skin, 5, "face"); cv.put(79, 40, skin, 4, "face")
    cv.fill(line_mask(W, H, [(70, 44), (77, 44)], 1) & face, skin, 1, "face")
    cv.fill(line_mask(W, H, [(68, 45), (74, 46)], 1) & face, skin, 2, "face")
    cv.put(75, 43, skin, 0, "face"); cv.put(76, 43, skin, 1, "face")
    # 頭髮（形狀由角色給）
    hm = poly_mask(W, H, hair_shape)
    cv.shade(hm, hair, part="hair", radius=6, bands=(-0.3, 0.3, 0.78, 9))
    drybrush(cv, hm, hair, 4, step=4, phase=1)
    cv.cast(["face"], ["hair"], 2, 2, 1, floor=1)
    # 眉：粗筆
    if brow == "fierce":
        cv.fill(poly_mask(W, H, [(18, 10), (30, 9), (48, 14), (47, 17), (30, 13), (17, 13)]), hair, 1, "brow")
        cv.fill(poly_mask(W, H, [(55, 15), (64, 11), (71, 11), (70, 13), (64, 14), (56, 18)]), hair, 1, "brow")
    else:
        cv.fill(poly_mask(W, H, [(20, 10), (34, 8), (46, 11), (45, 13), (33, 11), (20, 13)]), hair, 1, "brow")
        cv.fill(poly_mask(W, H, [(56, 12), (64, 9), (71, 10), (70, 12), (64, 12), (57, 14)]), hair, 1, "brow")
    k = eye_key(iris, accent, skin)
    cv.stamp(EYE_NEAR_YOUNG if young else EYE_NEAR_FIERCE, 26, 17, k, part="eye")
    cv.stamp(EYE_FAR_YOUNG if young else EYE_FAR_FIERCE, 58, 18, k, part="eye")
    return face


def speed_lines(cv, y_list, x0, x1, material="ink", level=4, part="fx"):
    for i, y in enumerate(y_list):
        a = x0 + (i * 7) % 11
        cv.fill(rect_mask(W, H, a, y, x1 - (i * 5) % 9, y), material, level, part)


# --------------------------------------------------------------- 兵器
def sword(cv, p0, p1, width=3):
    """劍：p0 護手端、p1 劍尖。刃面三階、劍脊高光。"""
    (x0, y0), (x1, y1) = p0, p1
    L = math.hypot(x1 - x0, y1 - y0)
    ux, uy = (x1 - x0) / L, (y1 - y0) / L
    nx, ny = -uy, ux
    blade = poly_mask(W, H, [(x0 + nx * width / 2, y0 + ny * width / 2), (x1 - ux * 4 + nx * width / 2, y1 - uy * 4 + ny * width / 2),
                             (x1, y1), (x1 - ux * 4 - nx * width / 2, y1 - uy * 4 - ny * width / 2),
                             (x0 - nx * width / 2, y0 - ny * width / 2)])
    cv.shade(blade, "steel", part="blade", radius=1.5, base=3)
    cv.fill(line_mask(W, H, [(x0, y0), (x1 - ux * 3, y1 - uy * 3)], 1) & blade, "steel", 5, "blade")
    guard = line_mask(W, H, [(x0 - nx * 6, y0 - ny * 6), (x0 + nx * 6, y0 + ny * 6)], 3)
    cv.shade(guard, "brass", part="guard", radius=1.5)
    grip = line_mask(W, H, [(x0, y0), (x0 - ux * 10, y0 - uy * 10)], 3)
    cv.shade(grip, "cloth_kd", part="grip", radius=1.2)
    # 劍光閃點
    gx, gy = x0 + ux * L * 0.6, y0 + uy * L * 0.6
    for dx, dy in [(0, 0), (1, 0), (-1, 0), (0, 1), (0, -1), (2, 0), (-2, 0), (0, -2), (0, 2)]:
        cv.put(round(gx + dx), round(gy + dy), "white", 5 if abs(dx) + abs(dy) < 2 else 4, "glint")


def saber(cv, p0, p1, curve=4):
    """單刀：刃背直、刃口弧，寬 4。"""
    (x0, y0), (x1, y1) = p0, p1
    L = math.hypot(x1 - x0, y1 - y0)
    ux, uy = (x1 - x0) / L, (y1 - y0) / L
    nx, ny = -uy, ux
    pts_back, pts_edge = [], []
    for t in np.linspace(0, 1, 9):
        bx, by = x0 + ux * L * t, y0 + uy * L * t
        wdt = 4 + curve * math.sin(math.pi * t * 0.8) * 0.6 if t < 0.95 else 1
        pts_back.append((bx, by))
        pts_edge.append((bx + nx * wdt, by + ny * wdt))
    blade = poly_mask(W, H, pts_back + pts_edge[::-1])
    cv.shade(blade, "steel", part="blade", radius=1.8, base=3)
    cv.fill(line_mask(W, H, pts_edge, 1) & blade, "steel", 5, "blade")
    cv.fill(line_mask(W, H, pts_back, 1) & blade, "steel", 1, "blade")
    guard = ellipse_mask(W, H, (x0 - 3, y0 - 3, x0 + 3, y0 + 3))
    cv.shade(guard, "brass", part="guard", radius=1.5)
    grip = line_mask(W, H, [(x0, y0), (x0 - ux * 8, y0 - uy * 8)], 3)
    cv.shade(grip, "verm_d", part="grip", radius=1.2)


def fist(cv, x, y, skin, wrap="gamb"):
    """握拳（拳面朝右）：四指關節、拇指壓在外、手腕纏布。(x, y) 為拳左上。"""
    palm = poly_mask(W, H, [(x + 4, y), (x + 22, y + 1), (x + 26, y + 5), (x + 26, y + 20), (x + 22, y + 24),
                            (x + 6, y + 24), (x + 2, y + 18)])
    cv.shade(palm, skin, part="fist", radius=5, bands=(-0.2, 0.25, 0.6, 0.9))
    # 指節分隔（橫向四指）
    for i in range(1, 4):
        yy = y + 1 + i * 5
        cv.fill(line_mask(W, H, [(x + 13, yy), (x + 25, yy)], 1) & palm, skin, 1, "fist")
        cv.fill(line_mask(W, H, [(x + 14, yy + 1), (x + 24, yy + 1)], 1) & palm, skin, 4, "fist")
    for i in range(4):
        cv.put(x + 24, y + 3 + i * 5, skin, 5, "fist")
    # 拇指
    thumb = poly_mask(W, H, [(x + 4, y + 16), (x + 18, y + 15), (x + 21, y + 18), (x + 17, y + 21), (x + 5, y + 21)])
    cv.shade(thumb, skin, part="thumb", radius=2.5)
    cv.seam(["thumb"], ["fist"], 2, 1)
    # 手腕纏布
    w = poly_mask(W, H, [(x - 12, y + 3), (x + 4, y + 1), (x + 4, y + 23), (x - 12, y + 21)])
    cv.shade(w, wrap, part="wrap", radius=3)
    for i in range(4):
        cv.fill(line_mask(W, H, [(x - 10 + i * 4, y + 2), (x - 13 + i * 4, y + 22)], 1) & w, wrap, 1, "wrap")


# --------------------------------------------------------------- 角色
def cut_disciple(gender):
    cv = Canvas(W, H)
    skin = "skin"
    speed_lines(cv, [6, 12, 33, 40, 45], 70, 119, "ink", 5)
    hair_shape = [(0, 0), (80, 0), (79, 6), (72, 9), (66, 7), (60, 10), (52, 7), (44, 10), (36, 7), (26, 9),
                  (16, 8), (12, 18), (14, 30), (8, 40), (0, 46)]
    if gender == "f":
        hair_shape = [(0, 0), (80, 0), (79, 7), (70, 10), (64, 8), (58, 11), (50, 8), (40, 11), (30, 8),
                      (18, 9), (14, 22), (16, 34), (12, 48), (0, 48)]
    face_base(cv, skin, "hair_kb", hair_shape, accent=("gamb", 3), young=True, brow="soft")
    # 草繩（藤黃）束髮一角
    cv.shade(line_mask(W, H, [(0, 12), (13, 0)], 3) & cv.part_mask("hair"), "gamb", part="rope", radius=1.2)
    cv.fill(line_mask(W, H, [(1, 13), (14, 1)], 1) & cv.part_mask("rope"), "gamb", 1, "rope")
    if gender == "f":
        # 垂辮
        for i, yy in enumerate(range(26, 48, 5)):
            cv.shade(ellipse_mask(W, H, (3 + (i % 2), yy, 11 + (i % 2), yy + 6)), "hair_kb", part="braid", radius=2)
    fist(cv, 90, 12, skin)
    cv.selout(skip_bottom=True, skip_left=True)
    return cv


def cut_shen():
    cv = Canvas(W, H)
    speed_lines(cv, [3, 9, 38, 44], 64, 119, "ink", 5)
    hair_shape = [(0, 0), (78, 0), (77, 4), (64, 5), (50, 5), (38, 6), (26, 6), (17, 9), (14, 20), (10, 34),
                  (4, 46), (0, 48)]
    face_base(cv, "skin", "hair_k", hair_shape, accent=("azure", 4), brow="fierce")
    # 灰白鬢角：乾筆刷在左側
    temple = poly_mask(W, H, [(6, 4), (16, 8), (14, 22), (11, 34), (5, 40)])
    cv.shade(temple, "hair_g", part="hair", radius=3, bands=(-0.3, 0.3, 0.78, 9))
    drybrush(cv, temple, "hair_g", 5, step=3)
    # 前額垂落一綹
    cv.fill(line_mask(W, H, [(58, 5), (63, 13), (64, 20)], 2), "hair_k", 2, "hair")
    cv.fill(line_mask(W, H, [(60, 5), (65, 12)], 1), "hair_k", 4, "hair")
    # 眼角細紋（中年）
    cv.fill(line_mask(W, H, [(22, 26), (19, 28)], 1), "skin", 1, "face")
    sword(cv, (84, 46), (119, 4), 3)
    cv.selout(skip_bottom=True, skip_left=True)
    return cv


def cut_chief():
    cv = Canvas(W, H)
    speed_lines(cv, [4, 10, 40, 46], 60, 119, "ink", 5)
    # 光頭：頭頂皮膚＋高光弧，耳後一圈短髮渣
    hair_shape = [(0, 30), (8, 24), (14, 30), (10, 48), (0, 48)]
    face_base(cv, "skin_tan", "hair_k", hair_shape, iris="leath_d", accent=("gamb", 4), brow="fierce",
              top=[(0, 14), (6, 6), (18, 1), (34, 0), (60, 0), (68, 2)])
    cv.fill(line_mask(W, H, [(10, 9), (18, 4), (30, 2)], 1) & cv.part_mask("face"), "skin_tan", 5, "face")
    cv.fill(line_mask(W, H, [(11, 10), (19, 5), (32, 3), (40, 3)], 1) & cv.part_mask("face"), "skin_tan", 4, "face")
    # 疤：斜過近眼
    cv.fill(line_mask(W, H, [(30, 6), (36, 14)], 1), "verm", 1, "scar")
    cv.fill(line_mask(W, H, [(42, 30), (46, 37)], 1), "verm", 1, "scar")
    cv.fill(line_mask(W, H, [(31, 6), (37, 14)], 1), "skin_tan", 4, "scar")
    # 黑羽披肩（左下）
    mant = poly_mask(W, H, [(0, 36), (12, 34), (24, 40), (30, 48), (0, 48)])
    cv.shade(mant, "dusk", part="mantle", radius=4)
    for i in range(5):
        cv.fill(line_mask(W, H, [(4 + i * 5, 48), (8 + i * 5, 38 + i)], 1) & mant, "dusk", 1, "mantle")
    # 雙刀交叉
    saber(cv, (84, 46), (119, 8), 5)
    saber(cv, (90, 6), (119, 40), 4)
    cv.selout(skip_bottom=True, skip_left=True)
    return cv


CUTS = {
    "disciple_m": lambda: cut_disciple("m"),
    "disciple_f": lambda: cut_disciple("f"),
    "shen_hanzhou": cut_shen,
    "bandit_chief": cut_chief,
}


def main(argv):
    prev = None
    if "--preview" in argv:
        prev = argv[argv.index("--preview") + 1]
        argv = [a for a in argv if a not in ("--preview", prev)]
    names = argv or list(CUTS)
    os.makedirs(OUT, exist_ok=True)
    imgs = []
    for n in names:
        cv = CUTS[n]()
        cv.save(os.path.join(OUT, f"{n}.png"))
        imgs.append(cv.rgba())
    if prev:
        preview(imgs, os.path.join(prev, "cutins.png"), 4, cols=1, bg=(58, 56, 64))
    files = sorted(f for f in os.listdir(OUT) if f.endswith(".png"))
    json.dump({"size": [W, H], "facing": "right", "flip_for_opponent": True,
               "anchor": "center", "note": "角色眼神＋兵器特寫，透明底；放在介面水墨帶（180×56）內。",
               "files": files, "ids": [f[:-4] for f in files]},
              open(os.path.join(OUT, "manifest.json"), "w"), ensure_ascii=False, indent=1)


if __name__ == "__main__":
    main(sys.argv[1:])
