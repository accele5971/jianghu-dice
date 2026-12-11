#!/usr/bin/env python3
"""角色小人 sprite sheet 產生器（32×32 一格；地圖與過招共用）。

用法：python3 tools/art/char_sprites.py [id ...] [--preview 目錄]
輸出：assets/sprites/<id>.png（4 欄 × 10 列）與 assets/sprites/manifest.json

列：0–3 行走 下左右上｜4–7 攻擊 下左右上（起勢、出招、收招、回位）｜
    8 受擊 下左右上｜9 待機呼吸 ×3（面向下）＋倒地。

做法：每一格先以 Figure 記錄各部件的「完整遮罩 + 材質」，再依方向鏡像（右 = 左的鏡像）
或旋轉（倒地），最後才著色與描邊，所以光源永遠在左上。頭部以 ASCII 手繪
（底稿臉 + 各角色髮型覆蓋），身體、四肢、兵器以參數姿勢程式繪製。
"""
import os, sys, json, math
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from char_lib import *

C = 32
OUT = os.path.join(ROOT, "assets/sprites")
DIRS = ["down", "left", "right", "up"]
ROWS = ["walk_down", "walk_left", "walk_right", "walk_up",
        "attack_down", "attack_left", "attack_right", "attack_up",
        "hurt", "idle_down+knockdown"]


def seg(p0, p1, w):
    """粗線段遮罩（矩形多邊形）。"""
    (x0, y0), (x1, y1) = p0, p1
    dx, dy = x1 - x0, y1 - y0
    L = math.hypot(dx, dy) or 1
    nx, ny = -dy / L * (w - 1) / 2, dx / L * (w - 1) / 2
    pts = [(x0 + nx, y0 + ny), (x1 + nx, y1 + ny), (x1 - nx, y1 - ny), (x0 - nx, y0 - ny)]
    m = poly_mask(C, C, pts)
    m |= line_mask(C, C, [p0, p1], 1)
    return m


def R(x0, y0, x1, y1):
    return rect_mask(C, C, x0, y0, x1, y1)


# =====================================================================  頭部（16×15）
# 底稿臉：S 皮膚（自動著色）、E 眼（墨）、W 眼高光、e 耳（皮膚自動）
FACE = {
    "down": """
................
................
.....SSSSSS.....
...SSSSSSSSSS...
..SSSSSSSSSSSS..
..SSSSSSSSSSSS..
.SSSSSSSSSSSSSS.
.SSSSSSSSSSSSSS.
.SSSSSSSSSSSSSS.
.SSWESSSSSSWESS.
.SSEESSSSSSEESS.
.SSSSSSSSSSSSSS.
..SSSSSSSSSSSS..
...SSSSSSSSSS...
.....SSSSSS.....
""",
    "left": """
................
................
.....SSSSSS.....
...SSSSSSSSSS...
..SSSSSSSSSSSS..
.SSSSSSSSSSSSSS.
.SSSSSSSSSSSSSS.
.SSSSSSSSSSSSSS.
.SSSSSSSSSSSSSS.
.SWESSSSSSSSSSS.
.SEESSSSSeeSSSS.
SSSSSSSSSeeSSSS.
.SSSSSSSSSSSSS..
..SSSSSSSSSSS...
....SSSSSSSS....
""",
    "up": """
................
................
.....SSSSSS.....
...SSSSSSSSSS...
..SSSSSSSSSSSS..
.SSSSSSSSSSSSSS.
.SSSSSSSSSSSSSS.
.SSSSSSSSSSSSSS.
.SSSSSSSSSSSSSS.
.SSSSSSSSSSSSSS.
eSSSSSSSSSSSSSSe
.SSSSSSSSSSSSSS.
..SSSSSSSSSSSS..
...SSSSSSSSSS...
.....SSSSSS.....
""",
}
# 閉眼（受擊、倒地、眨眼）替換用
CLOSED = {"down": [(".SSWESSSSSSWESS.", ".SSSSSSSSSSSSSS."), (".SSEESSSSSSEESS.", ".SSEESSSSSSEESS.")],
          "left": [(".SWESSSSSSSSSSS.", ".SSSSSSSSSSSSSS."), (".SEESSSSSeeSSSS.", ".SEESSSSSeeSSSS.")]}
HURT = {"down": [(".SSWESSSSSSWESS.", ".SSESSSSSSSSESS."), (".SSEESSSSSSEESS.", ".SSSESSSSSSESSS.")],
        "left": [(".SWESSSSSSSSSSS.", ".SSESSSSSSSSSSS."), (".SEESSSSSeeSSSS.", ".SSSESSSSeeSSSS.")]}


def head_art(face_dir, hair_rows, eyes="open"):
    base = FACE[face_dir].strip("\n").split("\n")
    sub = {"closed": CLOSED, "hurt": HURT}.get(eyes, {}).get(face_dir, [])
    for a, b in sub:
        base = [b if r == a else r for r in base]
    hair = hair_rows.strip("\n").split("\n") if hair_rows else []
    out = []
    for y in range(15):
        row = list(base[y])
        if y < len(hair):
            for x, ch in enumerate(hair[y][:16]):
                if ch != ".":
                    row[x] = " " if ch == "x" else ch
        out.append("".join(row))
    return out


def add_head(fig, spec, d, x0, y0, eyes="open"):
    face_dir = "left" if d in ("left", "right") else d
    art = head_art(face_dir, spec["hair"][face_dir], eyes)
    hm = spec.get("hair_mat", "hair_kb")
    sk = spec.get("skin", "skin")
    masks = {}
    for y, row in enumerate(art):
        for x, ch in enumerate(row):
            X, Y = x0 + x, y0 + y
            if 0 <= X < C and 0 <= Y < C and ch not in ". ":
                masks.setdefault(ch, np.zeros((C, C), bool))[Y, X] = True
    keymap = {
        "S": ("auto", sk, "face", dict(radius=3.5, bands=(-0.15, 0.3, 0.7, 9))),
        "e": ("fixed", sk, "face", 2),
        "E": ("fixed", "ink", "eye", 0),
        "W": ("fixed", "white_eye", "eye", 5),
        "M": ("fixed", sk, "eye", 1),
        "r": ("fixed", "blush", "eye", 3),
        "H": ("auto", hm, "hair", dict(radius=3.5, bands=(-0.3, 0.3, 0.75, 9))),
        "h": ("fixed", hm, "hair", 1),
        "l": ("fixed", hm, "hair", 4),
        "G": ("auto", spec.get("hair2", "hair_g"), "hair", dict(radius=1.5, bands=(-0.3, 0.3, 0.75, 9))),
    }
    keymap.update(spec.get("head_keys", {}))
    order = ["S", "e", "H", "G"] + [k for k in masks if k not in ("S", "e", "H", "G")]
    for ch in order:
        if ch not in masks:
            continue
        kind, mt, part, arg = keymap[ch]
        if kind == "auto":
            # 頭髮遮罩用「頭髮+臉」整顆頭的圓頂算光，免得瀏海邊緣變亮
            fig.add(masks[ch], mt, part, **arg)
        else:
            fig.add_fixed(masks[ch], mt, arg, part)


# =====================================================================  身體
def add_body(fig, spec, d, pose):
    """d 為 down / left / up（right 由 left 鏡像）。pose 見 make_pose。"""
    b = pose.get("bob", 0)
    lx = pose.get("lean", 0)       # 上半身水平位移（左向圖中負值＝向前）
    top, sleeve, pants = spec["top"], spec.get("sleeve", spec["top"]), spec["pants"]
    shoes, skin = spec.get("shoes", "leath_d"), spec.get("skin", "skin")
    robe = spec.get("robe", 0)      # 衣襬下緣再往下幾格（長袍）
    wide = spec.get("wide", 0)      # 體格加寬
    belly = spec.get("belly", 0)
    hip_y = 24 + b
    layers_after = []

    def leg(hip, foot, part):
        hx, hy = hip
        fx, fy = foot
        m = seg((hx, hy), (fx, fy - 2), 3)
        fig.add(m, pants, part, radius=1.5, base=3)
        if spec.get("shins"):
            fig.add(seg((fx, fy - 4), (fx, fy - 2), 3) & m, spec["shins"], part, radius=1.2)
        if d == "left":
            sh = R(fx - 2, fy - 1, fx + 1, fy)
        else:
            sh = R(fx - 1, fy - 1, fx + 1, fy)
        fig.add(sh, shoes, part + "_shoe", radius=1.2)

    def arm(sh, hand, part, show_hand=True):
        m = seg(sh, hand, 3)
        fig.add(m, sleeve, part, radius=1.4)
        if spec.get("bracer"):
            hx, hy = hand
            fig.add(seg(((sh[0] + hand[0] * 2) / 3, (sh[1] + hand[1] * 2) / 3), hand, 3), spec["bracer"], part, radius=1.2)
        if show_hand:
            hx, hy = hand
            fig.add(R(hx - 1, hy, hx, hy + 1), spec.get("hand_mat", skin), part + "_hand", radius=1.0, base=3)

    feet = pose["feet"]
    hands = pose["hands"]
    if d in ("down", "up"):
        sL, sR = (10 - wide + lx, 16 + b), (21 + wide + lx, 16 + b)
        # 腿
        leg((13 + lx // 2, hip_y), feet[0], "legL")
        leg((18 + lx // 2, hip_y), feet[1], "legR")
        # 軀幹
        tpts = [(11 - wide, 15), (20 + wide, 15), (21 + wide, 17), (21 + wide + belly, 21), (20 + wide, 24 + robe),
                (11 - wide, 24 + robe), (10 - wide - belly, 21), (10 - wide, 17)]
        torso = poly_mask(C, C, [(x + lx, y + b) for x, y in tpts])
        if robe:
            skirt = poly_mask(C, C, [(10 - wide + lx, 22 + b), (21 + wide + lx, 22 + b), (22 + wide + lx, 25 + robe + b - 1),
                                     (9 - wide + lx, 25 + robe + b - 1)])
            torso |= skirt
        wp = pose.get("weapon")
        if wp and d == "up":
            add_weapon(fig, spec, wp, hands)
        fig.add(torso, top, "torso", radius=2.5)
        for f in spec.get("torso_extra", []):
            f(fig, d, lx, b)
        if spec.get("belt"):
            fig.add(R(10 - wide + lx, 21 + b, 21 + wide + lx, 22 + b) & torso, spec["belt"], "belt", radius=1.2)
        if d == "down" and spec.get("collar"):
            fig.add_fixed(seg((13 + lx, 15 + b), (16 + lx, 19 + b), 1) | seg((18 + lx, 15 + b), (16 + lx, 18 + b), 1),
                          spec["collar"][0], spec["collar"][1], "collar")
        raised = [i for i in (0, 1) if hands[i][1] < 15]
        for i, (s_, nm) in enumerate(((sL, "armL"), (sR, "armR"))):
            if i not in raised:
                arm(s_, hands[i], nm)
        add_head(fig, spec, d, 8 + lx + pose.get("hx", 0), 1 + b + pose.get("hy", 0), pose.get("eyes", "open"))
        for f in spec.get("head_extra", []):
            f(fig, d, 8 + lx + pose.get("hx", 0), 1 + b + pose.get("hy", 0))
        for i, (s_, nm) in enumerate(((sL, "armL"), (sR, "armR"))):
            if i in raised:
                arm(s_, hands[i], nm)
        if wp and d == "down":
            add_weapon(fig, spec, wp, hands)
    else:  # left（面向左）
        leg((16 + lx // 2, hip_y), feet[1], "legB")      # 後腿
        sh = (15 + lx, 16 + b)
        wp = pose.get("weapon")
        # 遠側手臂（在身後）
        fig.add(seg((17 + lx, 16 + b), hands[1], 3), sleeve, "armB", radius=1.4)
        hx, hy = hands[1]
        fig.add(R(hx - 1, hy, hx, hy + 1), spec.get("hand_mat", skin), "armB_hand", radius=1, base=2)
        leg((15 + lx // 2, hip_y), feet[0], "legF")      # 前腿
        tpts = [(12, 15), (19, 15), (20, 18), (19 + belly, 21), (19, 24 + robe), (12, 24 + robe), (12 - belly, 21), (11, 18)]
        torso = poly_mask(C, C, [(x + lx - (wide // 2), y + b) if x < 16 else (x + lx + (wide + 1) // 2, y + b) for x, y in tpts])
        if robe:
            torso |= poly_mask(C, C, [(11 + lx, 22 + b), (20 + lx, 22 + b), (21 + lx, 24 + robe + b), (10 + lx, 24 + robe + b)])
        fig.add(torso, top, "torso", radius=2.5)
        for f in spec.get("torso_extra", []):
            f(fig, d, lx, b)
        if spec.get("belt"):
            fig.add(R(11 + lx - wide // 2, 21 + b, 20 + lx + wide // 2, 22 + b) & torso, spec["belt"], "belt", radius=1.2)
        add_head(fig, spec, d, 7 + lx + pose.get("hx", 0), 1 + b + pose.get("hy", 0), pose.get("eyes", "open"))
        for f in spec.get("head_extra", []):
            f(fig, d, 7 + lx + pose.get("hx", 0), 1 + b + pose.get("hy", 0))
        if wp:
            add_weapon(fig, spec, wp, hands, behind=False)
        arm(sh, hands[0], "armF")


def add_weapon(fig, spec, wp, hands, behind=False):
    """wp = (手 0/1, 角度（度，0＝朝右、90＝朝下）, 是否加劍光)。"""
    kind = spec.get("weapon")
    if not kind or kind == "fist":
        if wp and len(wp) > 2 and wp[2]:
            add_swoosh(fig, hands[wp[0]], wp[1], 6)
        return
    hi, ang, trail = wp[0], wp[1], (wp[2] if len(wp) > 2 else False)
    hx, hy = hands[hi]
    a = math.radians(ang)
    ux, uy = math.cos(a), math.sin(a)
    L = {"sword": 10, "saber": 9, "twin": 7, "club": 7, "jug": 0}[kind]
    if kind == "jug":
        return
    # 握把（反方向 2 格）
    gx, gy = hx - ux * 2, hy - uy * 2
    tip = (hx + ux * L, hy + uy * L)
    if kind in ("sword",):
        fig.add_fixed(line_mask(C, C, [(hx + ux, hy + uy), tip], 1), "steel", 4, "blade")
        fig.add_fixed(line_mask(C, C, [(round(hx + ux * 2), round(hy + uy * 2)), (round(tip[0]), round(tip[1]))], 1)
                      & shift(line_mask(C, C, [(hx + ux, hy + uy), tip], 1), 0, 0), "steel", 5, "blade")
    elif kind in ("saber", "twin"):
        m = line_mask(C, C, [(hx + ux, hy + uy), tip], 1)
        m |= line_mask(C, C, [(hx + ux - uy, hy + uy + ux), (tip[0] - uy * 1.2, tip[1] + ux * 1.2)], 1)
        fig.add(m, "steel", "blade", radius=1.0, base=3)
    elif kind == "club":
        fig.add(seg((hx + ux, hy + uy), tip, 2), "leather", "blade", radius=1.0)
        fig.add(seg((hx + ux * (L - 2), hy + uy * (L - 2)), tip, 3), "iron", "blade", radius=1.0)
    # 護手
    fig.add_fixed(line_mask(C, C, [(hx - uy * 1.5, hy + ux * 1.5), (hx + uy * 1.5, hy - ux * 1.5)], 1),
                  "brass", 3, "guard")
    fig.add_fixed(line_mask(C, C, [(hx, hy), (gx, gy)], 1), "leath_d", 2, "grip")
    if trail:
        add_swoosh(fig, (hx, hy), ang, L + 1)
    if kind == "twin" and len(wp) > 3:
        add_weapon(fig, dict(spec, weapon="saber"), wp[3], hands)


def add_swoosh(fig, center, ang, r):
    """劍光弧：以手為圓心、往回掃 70° 的弧，兩階亮色。"""
    cx, cy = center
    pts = []
    for k in range(0, 8):
        a = math.radians(ang - 70 + k * 10)
        pts.append((cx + math.cos(a) * r, cy + math.sin(a) * r))
    m = line_mask(C, C, pts, 1)
    m2 = line_mask(C, C, pts[3:], 1)
    inner = []
    for k in range(3, 8):
        a = math.radians(ang - 70 + k * 10)
        inner.append((cx + math.cos(a) * (r - 1), cy + math.sin(a) * (r - 1)))
    fig.add_fixed(line_mask(C, C, inner, 1) & ~m, "azure_l", 4, "fx")
    fig.add_fixed(m, "white", 4, "fx")
    fig.add_fixed(m2, "white", 5, "fx")


# =====================================================================  姿勢
def make_pose(d, action, f, spec):
    """回傳 pose dict。d ∈ down/left/up。座標為格內絕對座標。"""
    big = spec.get("wide", 0)
    if d in ("down", "up"):
        base_feet = [(13, 30), (18, 30)]
        base_hands = [(9 - big, 22), (22 + big, 22)]
    else:
        base_feet = [(14, 30), (17, 30)]
        base_hands = [(15, 22), (17, 21)]
    p = dict(bob=0, lean=0, feet=list(base_feet), hands=list(base_hands))
    if action == "walk":
        if d in ("down", "up"):
            if f == 1:
                p["feet"] = [(13, 30), (18, 28)]; p["hands"] = [(10 - big, 23), (22 + big, 20)]; p["bob"] = 0
            elif f == 3:
                p["feet"] = [(13, 28), (18, 30)]; p["hands"] = [(9 - big, 20), (21 + big, 23)]
            else:
                p["bob"] = 0
        else:
            if f == 1:
                p["feet"] = [(12, 30), (19, 30)]; p["hands"] = [(12, 22), (19, 21)]; p["bob"] = 1
            elif f == 3:
                p["feet"] = [(18, 30), (13, 30)]; p["hands"] = [(18, 22), (13, 21)]; p["bob"] = 1
    elif action == "idle":
        if f == 1:
            p["bob"] = 1
            p["hands"] = [(9 - big, 23), (22 + big, 23)]
        if f == 2:
            p["eyes"] = "closed"
    elif action == "hurt":
        p["eyes"] = "hurt"
        if d == "down":
            p["bob"] = -1; p["hands"] = [(7 - big, 17), (24 + big, 17)]; p["feet"] = [(12, 30), (19, 30)]
        elif d == "up":
            p["bob"] = -1; p["hands"] = [(7 - big, 17), (24 + big, 17)]; p["feet"] = [(12, 30), (19, 30)]
        else:
            p["lean"] = 2; p["hx"] = 1; p["hands"] = [(20, 17), (21, 16)]; p["feet"] = [(15, 30), (19, 30)]
    elif action == "attack":
        p.update(attack_pose(d, f, spec))
    return p


def attack_pose(d, f, spec):
    w = spec.get("weapon", "fist")
    armed = w not in ("fist", "jug", None)
    if d == "left":
        if f == 0:   # 起勢：後坐、手往後收
            return dict(lean=1, bob=1, feet=[(13, 30), (19, 30)], hands=[(19, 19), (21, 20)],
                        weapon=(0, -40, False) if armed else None)
        if f == 1:   # 出招：前撲，手臂全伸
            return dict(lean=-3, bob=1, feet=[(10, 30), (19, 30)], hands=[(7, 19), (19, 21)],
                        weapon=(0, 180 if armed else 180, True))
        if f == 2:   # 收招
            return dict(lean=-2, bob=1, feet=[(11, 30), (18, 30)], hands=[(9, 23), (18, 21)],
                        weapon=(0, 135 if armed else 180, False))
        return dict(lean=0, bob=0, feet=[(14, 30), (17, 30)], hands=[(13, 21), (17, 21)],
                    weapon=(0, 120, False) if armed else None)
    if d == "down":
        if f == 0:
            return dict(bob=1, feet=[(12, 30), (19, 30)], hands=[(9, 20), (23, 15)],
                        weapon=(1, -60, False) if armed else None)
        if f == 1:
            return dict(bob=1, feet=[(12, 30), (19, 30)], hands=[(9, 21), (17, 26)],
                        weapon=(1, 100, True) if armed else (1, 90, True))
        if f == 2:
            return dict(bob=1, feet=[(12, 30), (19, 30)], hands=[(9, 21), (15, 25)],
                        weapon=(1, 140, False) if armed else None)
        return dict(bob=0, feet=[(13, 30), (18, 30)], hands=[(9, 22), (22, 22)],
                    weapon=(1, 60, False) if armed else None)
    # up（背面）
    if f == 0:
        return dict(bob=1, feet=[(12, 30), (19, 30)], hands=[(9, 21), (23, 19)],
                    weapon=(1, 60, False) if armed else None)
    if f == 1:
        return dict(bob=0, feet=[(12, 30), (19, 30)], hands=[(9, 21), (18, 8)],
                    weapon=(1, -90, True) if armed else (1, -90, True))
    if f == 2:
        return dict(bob=0, feet=[(12, 30), (19, 30)], hands=[(9, 21), (20, 11)],
                    weapon=(1, -60, False) if armed else None)
    return dict(bob=0, feet=[(13, 30), (18, 30)], hands=[(9, 22), (22, 22)],
                weapon=(1, 60, False) if armed else None)


# =====================================================================  組格
def frame(spec, d, action, f):
    dd = "left" if d == "right" else d
    pose = make_pose(dd, action, f, spec)
    builder = spec.get("builder", human)
    fig = builder(spec, dd, pose, action, f)
    if d == "right":
        fig = fig.mirror()
    return fig


def human(spec, d, pose, action, f):
    fig = Figure(C, C)
    add_body(fig, spec, d, pose)
    for fn in spec.get("post", []):
        fn(fig, d, pose)
    return fig


def render(fig, spec):
    cv = fig.render(cast=[(("face",), ("hair",), 1, 1)],
                    seams=[(("armL", "armR", "armF", "armL_hand", "armR_hand", "armF_hand"), ("torso", "belt"))])
    return cv


def knockdown(spec):
    if spec.get("knockdown"):
        return spec["knockdown"](spec)
    pose = make_pose("left", "idle", 0, spec)
    pose["eyes"] = "closed"
    pose["hands"] = [(13, 23), (18, 23)]
    builder = spec.get("builder", human)
    fig = builder(dict(spec, weapon=None), "left", pose, "down", 0)
    fig = fig.rot90(-1)          # 順時針：頭朝右、腳朝左
    return fig.shift(0, 8)


def sheet(spec):
    img = Image.new("RGBA", (C * 4, C * 10), (0, 0, 0, 0))
    def put(fig, col, row):
        cv = render(fig, spec)
        img.alpha_composite(cv.rgba(), (col * C, row * C))
    for r, d in enumerate(DIRS):
        for f in range(4):
            put(frame(spec, d, "walk", f), f, r)
    if spec.get("attack", True):
        for r, d in enumerate(DIRS):
            for f in range(4):
                put(frame(spec, d, "attack", f), f, 4 + r)
        for c, d in enumerate(DIRS):
            put(frame(spec, d, "hurt", 0), c, 8)
    for f in range(3):
        put(frame(spec, "down", "idle", f), f, 9)
    if spec.get("attack", True):
        put(knockdown(spec), 3, 9)
    return img


# =====================================================================  角色
HAIR_DISCIPLE_M = {
    "down": """
.......HH.......
......HHHH......
.....HggggH.....
...HHHHHHHHHH...
..HHHHHHHHHHHH..
.HHHHHHHHHHHHHH.
.HHHHhHHHhHHHHH.
.HHHH.HH..HHH.H.
.HH.......H...H.
.H............H.
""",
    "left": """
..........HH....
.........HHHH...
.....HHHHgggg...
...HHHHHHHHHHH..
..HHHHHHHHHHHHH.
.HHHHHHHHHHHHHH.
.HHHHHHHHHHHHHH.
.H.HH.HHHHHHHHH.
...H.....HHHHHH.
.........HHHHH..
..........HHH...
""",
    "up": """
.......HH.......
......HHHH......
.....HggggH.....
...HHHHHHHHHH...
..HHHHHHHHHHHH..
.HHHHHHHHHHHHHH.
.HHHHHHHHHHHHHH.
.HHHHHHHHHHHHHH.
.HHHHHHHHHHHHHH.
.HHHHHHHHHHHHHH.
.HHHHHHHHHHHHHH.
.HHHHHHHHHHHHHH.
..HHHHHHHHHHHH..
...HHHHHHHHHH...
""",
}
HAIR_DISCIPLE_F = {
    "down": """
................
................
....HHHHHHHH....
..HHHHHHHHHHHH..
.HHHHHHHHHHHHHH.
.HHHHHHHHHHHHHH.
.HHHhHHHHHHhHHH.
.HHH..HHHH..HHH.
.HH..........HH.
HH............HH
HH............HH
HH............HH
gH............Hg
HH............HH
.H............H.
""",
    "left": """
................
................
....HHHHHHHH....
..HHHHHHHHHHHH..
.HHHHHHHHHHHHHH.
.HHHHHHHHHHHHHH.
.HHHHHHHHHHHHHH.
.H.HH.HHHHHHHHH.
...H.....HHHHHH.
.........HHHHHH.
..........HHHHH.
..........HHHH..
..........gHH...
..........HH....
..........HH....
""",
    "up": """
................
................
....HHHHHHHH....
..HHHHHHHHHHHH..
.HHHHHHHHHHHHHH.
.HHHHHHHHHHHHHH.
.HHHHHHHHHHHHHH.
.HHHHHHHHHHHHHH.
.HHHHHHhHHHHHHH.
.HHHHHHhHHHHHHH.
HHHHHHHhHHHHHHHH
HHHHHHHHHHHHHHHH
gHHHHHHHHHHHHHHg
HH.HHHHHHHHHH.HH
.H..HHHHHHHH..H.
""",
}

GAMB_KEYS = {"g": ("auto", "gamb", "hair", dict(radius=1.0, base=3))}


def sash_tail(fig, d, lx, b):
    """燕歸的藤黃腰帶結。"""
    if d == "down":
        fig.add(R(12 + lx, 23 + b, 13 + lx, 25 + b), "gamb", "belt", radius=1.0)
    elif d == "left":
        fig.add(R(18 + lx, 22 + b, 19 + lx, 25 + b), "gamb", "belt", radius=1.0)


def disciple(gender):
    return dict(
        hair=HAIR_DISCIPLE_M if gender == "m" else HAIR_DISCIPLE_F,
        hair_mat="hair_kb", head_keys=GAMB_KEYS,
        top="hemp_d", pants="hemp_d", shoes="gamb", belt="gamb", collar=("paper", 3),
        weapon="fist", torso_extra=[sash_tail])


# ---------------------------------------------------------------- 沈寒舟
HAIR_SHEN = {
    "down": """
......HH........
.....HHHHp......
.....HHHHH......
...HHHHHHHHHH...
..HHHHHHHHHHHH..
.HHHHHHHHHHHHHH.
.GHHHHHHHHhHHHG.
.GH.......hH.HG.
.G............G.
................
................
................
......CCCC......
.....CC..CC.....
......CCCC......
""",
    "left": """
..........HH....
.........HHHHp..
.....HHHHHHHH...
...HHHHHHHHHHH..
..HHHHHHHHHHHHH.
.HHHHHHHHHHHHHH.
.HHHHHHHHHHHHHH.
.h...HGHHHHHHHH.
.....HGGHHHHHHH.
......GG..HHHHH.
...........HHH..
............H...
.CC.............
.CCC............
..CC............
""",
    "up": """
......HH........
.....HHHHp......
.....HHHHH......
...HHHHHHHHHH...
..HHHHHHHHHHHH..
.HHHHHHHHHHHHHH.
.HHHHHHHHHHHHHH.
.HHHHHHHHHHHHHH.
.GHHHHHHHHHHHHG.
.GHHHHHHHHHHHHG.
GGHHHHHHHHHHHHGG
.GHHHHHHHHHHHHG.
..HHHHHHHHHHHH..
...HHHHHHHHHH...
""",
}


def shen_vest(fig, d, lx, b):
    """羊皮坎肩（毛邊）＋腰間酒葫蘆。"""
    if d == "down":
        L = poly_mask(C, C, [(10 + lx, 16 + b), (14 + lx, 15 + b), (14 + lx, 23 + b), (10 + lx, 23 + b)])
        Rr = poly_mask(C, C, [(17 + lx, 15 + b), (21 + lx, 16 + b), (21 + lx, 23 + b), (17 + lx, 23 + b)])
        fig.add(L | Rr, "leather", "vest", radius=1.6)
        fig.add_fixed(R(14 + lx, 15 + b, 14 + lx, 23 + b) | R(17 + lx, 15 + b, 17 + lx, 23 + b), "fleece", 4, "vest")
        g = R(20 + lx, 22 + b, 22 + lx, 25 + b)
        fig.add(g, "gamb", "gourd", radius=1.2, base=2)
    elif d == "left":
        Vm = poly_mask(C, C, [(12 + lx, 15 + b), (18 + lx, 15 + b), (18 + lx, 23 + b), (12 + lx, 23 + b)])
        fig.add(Vm, "leather", "vest", radius=1.6)
        fig.add_fixed(R(12 + lx, 15 + b, 12 + lx, 23 + b), "fleece", 4, "vest")
        fig.add(R(17 + lx, 22 + b, 19 + lx, 25 + b), "gamb", "gourd", radius=1.2, base=2)
    else:
        Vm = poly_mask(C, C, [(10 + lx, 16 + b), (21 + lx, 16 + b), (21 + lx, 23 + b), (10 + lx, 23 + b)])
        fig.add(Vm, "leather", "vest", radius=2)
        fig.add_fixed(R(10 + lx, 16 + b, 21 + lx, 16 + b), "fleece", 4, "vest")


SHEN_KEYS = {"p": ("fixed", "leather", "hair", 4), "C": ("fixed", "hair_g", "beard", 2)}

# ---------------------------------------------------------------- 馬賊
HAIR_HORSE = {
    "down": """
................
................
....TTTTTTTT....
..TTTTTTTTTTTT..
.TTTTTTTTTTTTTT.
.TTtTTTTTTtTTTT.
.TTTTTTTTTTTTTT.
.HH..........HH.
.H............H.
................
................
.KKKKKKKKKKKKKK.
..KKKKKKKKKKKK..
...KKKKKKKKKK...
.....KKKKKK.....
""",
    "left": """
................
................
....TTTTTTTT....
..TTTTTTTTTTTT..
.TTTTTTTTTTTTTT.
.TTTTTTTTtTTTTT.
.TTTTTTTTTTTTTTT
.HHH.HHHHHHHHHTT
.......HHHHHHH.T
..........HHHH..
................
KKKKKKKK........
.KKKKKKKKK......
..KKKKKKKK......
....KKKKKK......
""",
    "up": """
................
................
....TTTTTTTT....
..TTTTTTTTTTTT..
.TTTTTTTTTTTTTT.
.TTTTTtTTTTTTTT.
.TTTTTTTTTTTTTT.
.HHHHHHTTHHHHHH.
.HHHHHTTTTHHHHH.
.HHHHHTTTTHHHHH.
eHHHHHHTTHHHHHHe
.HHHHHHHHHHHHHH.
..HHHHHHHHHHHH..
...HHHHHHHHHH...
""",
}
HORSE_KEYS = {"T": ("auto", "hemp_d", "wrap", dict(radius=2.5)), "t": ("fixed", "hemp_d", "wrap", 1),
              "K": ("auto", "verm_d", "mask", dict(radius=2.0))}

# ---------------------------------------------------------------- 醉漢
HAIR_DRUNK = {
    "down": """
................
...H..H..H......
..HHHHHHHHHHH...
.HHHHHHHHHHHHH..
.HHHHHHHHHHHHHH.
.HHHHHHHHHHHHHH.
.HHhHHH.HHhHHHH.
.HH.H.....H.HHH.
.H............H.
................
..r..........r..
.......rr.......
....MMMMMM......
.....CCCCCC.....
................
""",
    "left": """
................
.....H..H..H....
....HHHHHHHHH...
...HHHHHHHHHHH..
..HHHHHHHHHHHHH.
.HHHHHHHHHHHHHH.
.HHHHHHHHHHHHHH.
.H.H..HHHHHHHHH.
.......HHHHHHHH.
.........HHHHHH.
..r........HHH..
rr...........H..
.MMM............
.CCC............
................
""",
    "up": """
................
...H..H..H......
..HHHHHHHHHHH...
.HHHHHHHHHHHHH..
.HHHHHHHHHHHHHH.
.HHHHHHHHHHHHHH.
.HHHHHHHHHHHHHH.
.HHHHHHHHHHHHHH.
.HHHHHHHHHHHHHH.
.HHHHHHHHHHHHHH.
eHHHHHHHHHHHHHHe
.HHHHHHHHHHHHHH.
..HHHHHHHHHHHH..
................
""",
}
DRUNK_KEYS = {"C": ("fixed", "hair_w", "beard", 2), "r": ("fixed", "blush", "eye", 3)}


def drunk_chest(fig, d, lx, b):
    """敞開的衣襟露出肚皮。"""
    if d == "down":
        fig.add(poly_mask(C, C, [(14 + lx, 15 + b), (17 + lx, 15 + b), (18 + lx, 21 + b), (13 + lx, 21 + b)]),
                "skin_mid", "chest", radius=2)
    elif d == "left":
        fig.add(poly_mask(C, C, [(11 + lx, 16 + b), (13 + lx, 16 + b), (13 + lx, 21 + b), (10 + lx, 21 + b)]),
                "skin_mid", "chest", radius=1.5)


def drunk_jug(fig, d, pose):
    """不出招的那隻手提著酒罈。"""
    hx, hy = pose["hands"][0 if d != "left" else 1]
    if d == "down":
        hx, hy = pose["hands"][0]
    m = ellipse_mask(C, C, (hx - 3, hy + 1, hx + 1, hy + 5))
    fig.add(m, "paper", "jug", radius=1.6, base=2)
    fig.add_fixed(R(hx - 2, hy + 1, hx, hy + 1), "verm", 2, "jug")


# ---------------------------------------------------------------- 地痞
HAIR_THUG = {
    "down": """
................
................
.....HHHHHH.....
...HHHHHHHHHH...
..BBBBBBBBBBBB..
.BBBBBBBBBBBBBB.
.BbBBBBBBBBBBbB.
.H............H.
................
..hhh......hhh..
................
................
................
.....MMMMM......
................
""",
    "left": """
................
................
.....HHHHHH.....
...HHHHHHHHHH...
..BBBBBBBBBBBBB.
.BBBBBBBBBBBBBBB
.BBBBBBBBBBBBBBB
.......HHHHHH.BB
.hhh....HHHHH..B
.........HHHH...
................
................
................
.MMM............
................
""",
    "up": """
................
................
.....HHHHHH.....
...HHHHHHHHHH...
..BBBBBBBBBBBB..
.BBBBBBBBBBBBBB.
.BBBBBBbbBBBBBB.
.HHHHHHBBHHHHHH.
.HHHHHHBBHHHHHH.
.HHHHHHHHHHHHHH.
eHHHHHHHHHHHHHHe
.HHHHHHHHHHHHHH.
..HHHHHHHHHHHH..
................
""",
}
THUG_KEYS = {"B": ("auto", "bamboo", "band", dict(radius=1.5)), "b": ("fixed", "bamboo", "band", 4)}

# ---------------------------------------------------------------- 禿鷲寨寨主
HAIR_CHIEF = {
    "down": """
................
................
................
....ll..........
................
................
................
................
..hhh......hhh..
................
................
.......v........
........v.......
....CCCCCCC.....
.....CCCCC......
""",
    "left": """
................
................
................
.....ll.........
................
................
................
................
.hhh............
................
..v.............
...v............
.CCCC...........
.CCCC...........
..CC............
""",
    "up": "",
}
CHIEF_KEYS = {"C": ("fixed", "hair_k", "beard", 2), "v": ("fixed", "verm", "eye", 1),
              "l": ("fixed", "skin_tan", "face", 5)}


def chief_mantle(fig, d, lx, b):
    """肩上的黑羽披肩（禿鷲），層層羽尖。"""
    if d in ("down", "up"):
        m = poly_mask(C, C, [(8 + lx, 17 + b), (12 + lx, 14 + b), (19 + lx, 14 + b), (23 + lx, 17 + b),
                             (22 + lx, 20 + b), (9 + lx, 20 + b)])
        fig.add(m, "dusk", "mantle", radius=1.8)
        tips = np.zeros((C, C), bool)
        for x in range(9, 23, 2):
            tips |= R(x + lx, 21 + b, x + lx, 21 + b)
        fig.add_fixed(tips, "dusk", 2, "mantle")
        fig.add_fixed(R(10 + lx, 17 + b, 21 + lx, 17 + b) & m, "dusk", 4, "mantle")
    else:
        m = poly_mask(C, C, [(10 + lx, 15 + b), (20 + lx, 14 + b), (21 + lx, 20 + b), (11 + lx, 20 + b)])
        fig.add(m, "dusk", "mantle", radius=1.8)
        tips = np.zeros((C, C), bool)
        for x in range(12, 21, 2):
            tips |= R(x + lx, 21 + b, x + lx, 21 + b)
        fig.add_fixed(tips, "dusk", 2, "mantle")


# ---------------------------------------------------------------- 裴九娘
HAIR_PEI = {
    "down": """
......HHHH......
.....HHHHHH.....
....KKKKKKKK....
..KKKKKKKKKKKK..
.HKKKKKKKKKKKKH.
.HHHHHHHHHHHHHH.
.HHHHH.HHHHHHHH.
.HH....H.....HH.
.H............H.
.H............H.
................
................
................
......MM........
................
""",
    "left": """
...........HHH..
..........HHHHH.
....KKKKKKKKKH..
..KKKKKKKKKKKK..
.KKKKKKKKKKKKKK.
.HHHHHHHHHHHHHH.
.HHHHHHHHHHHHHH.
.H.H...HHHHHHHH.
.......HHHHHHH..
.........HHHHH..
..........HHH...
................
................
.MM.............
................
""",
    "up": """
......HHHH......
.....HHHHHH.....
....KKKKKKKK....
..KKKKKKKKKKKK..
.KKKKKKKKKKKKKK.
.HHHHHHHHHHHHHH.
.HHHHHHHHHHHHHH.
.HHHHHHHHHHHHHH.
.HHHHHHHHHHHHHH.
.HHHHHHHHHHHHHH.
eHHHHHHHHHHHHHHe
.HHHHHHHHHHHHHH.
..HHHHHHHHHHHH..
................
""",
}
PEI_KEYS = {"K": ("auto", "verm_d", "scarf", dict(radius=2.0)), "M": ("fixed", "verm", "eye", 2)}


def pei_apron(fig, d, lx, b):
    if d == "down":
        fig.add(poly_mask(C, C, [(12 + lx, 18 + b), (19 + lx, 18 + b), (20 + lx, 27 + b), (11 + lx, 27 + b)]),
                "hemp", "apron", radius=2, base=3)
    elif d == "left":
        fig.add(poly_mask(C, C, [(11 + lx, 18 + b), (14 + lx, 18 + b), (14 + lx, 27 + b), (10 + lx, 27 + b)]),
                "hemp", "apron", radius=1.5, base=3)


# ---------------------------------------------------------------- 雷震岳
HAIR_LEI = {
    "down": """
................
................
....HHHHHHHH....
..HHHHHHHHHHHH..
.HHHHHHHHHHHHHH.
.KKKKKKKKKKKKKK.
.HHHHHHHHHHHHHH.
.H............H.
..hhhh....hhhh..
................
.C............C.
.CC..........CC.
.CCCCMMMMMMCCCC.
..CCCCCCCCCCCC..
....CCCCCCCC....
""",
    "left": """
................
................
....HHHHHHHH....
..HHHHHHHHHHHH..
.HHHHHHHHHHHHHH.
.KKKKKKKKKKKKKKK
.HHHHHHHHHHHHHKK
.H.....HHHHHHH.K
.hhhh....HHHHH..
.......C..HHHH..
.....CCC........
.....CCCC.......
.MMCCCCCC.......
.CCCCCCCC.......
..CCCCCC........
""",
    "up": """
................
................
....HHHHHHHH....
..HHHHHHHHHHHH..
.HHHHHHHHHHHHHH.
.KKKKKKKKKKKKKK.
.HHHHHHKKHHHHHH.
.HHHHHHKKHHHHHH.
.HHHHHHHHHHHHHH.
.HHHHHHHHHHHHHH.
CHHHHHHHHHHHHHHC
.HHHHHHHHHHHHHH.
..HHHHHHHHHHHH..
................
""",
}
LEI_KEYS = {"K": ("auto", "leath_d", "band", dict(radius=1.2, base=3)),
            "C": ("auto", "hair_k", "beard", dict(radius=2.0, bands=(-0.3, 0.3, 0.75, 9))),
            "M": ("fixed", "skin_mid", "eye", 0)}


def lei_pauldrons(fig, d, lx, b):
    if d in ("down", "up"):
        for x0 in (7, 19):
            fig.add(ellipse_mask(C, C, (x0 + lx, 14 + b, x0 + 5 + lx, 18 + b)), "iron", "pauldron", radius=1.8)
    else:
        fig.add(ellipse_mask(C, C, (12 + lx, 14 + b, 18 + lx, 18 + b)), "iron", "pauldron", radius=1.8)


# ---------------------------------------------------------------- 沙狼（四足）
def wolf(spec, d, pose, action, f):
    fig = Figure(C, C)
    fur, back, belly = "hemp", "leather", "paper"
    eye_m = ("gamb", 4)
    closed = action in ("hurt", "down") or (action == "idle" and f == 2)
    def legs(xs, y0, lift, part):
        for i, x in enumerate(xs):
            dy = lift[i]
            fig.add(R(x, y0, x + 1, 29 - dy), fur, part, radius=1.0, base=2)
            fig.add_fixed(R(x, 30 - dy, x + 1, 30 - dy), "leath_d", 2, part)
    if d == "left":
        bx, by, hy, mouth = 0, 0, 0, False
        lift = [0, 0, 0, 0]
        if action == "walk":
            lift = [[0, 0, 0, 0], [2, 0, 0, 2], [0, 0, 0, 0], [0, 2, 2, 0]][f]
            by = 1 if f in (1, 3) else 0
        elif action == "idle":
            by = 1 if f == 1 else 0
        elif action == "attack":
            bx, by, hy, mouth, lift = [(2, 2, 2, False, [0, 0, 0, 0]), (-4, -3, -3, True, [5, 5, 0, 0]),
                                       (-3, 0, 1, True, [0, 0, 1, 1]), (0, 0, 0, False, [0, 0, 0, 0])][f]
        elif action == "hurt":
            bx, by, hy = 2, -1, -1
        legs([20 + bx, 23 + bx], 24 + by, [lift[2], lift[3]], "legB")
        tail = poly_mask(C, C, [(24 + bx, 17 + by), (28 + bx, 17 + by), (31 + bx, 21 + by), (30 + bx, 24 + by), (27 + bx, 22 + by), (24 + bx, 20 + by)])
        fig.add(tail, fur, "tail", radius=1.6)
        body = ellipse_mask(C, C, (7 + bx, 16 + by, 26 + bx, 26 + by))
        fig.add(body, fur, "body", radius=3)
        fig.add(ellipse_mask(C, C, (9 + bx, 15 + by, 25 + bx, 20 + by)) & body, back, "body", radius=1.5)
        fig.add(ellipse_mask(C, C, (5 + bx, 15 + by, 13 + bx, 25 + by)), fur, "ruff", radius=2.5)
        fig.add(ellipse_mask(C, C, (11 + bx, 22 + by, 22 + bx, 26 + by)) & body, belly, "body", radius=1.5, base=2)
        legs([8 + bx, 11 + bx], 23 + by, [lift[0], lift[1]], "legF")
        # 頭（朝左）
        hx, hyy = 1 + bx, 11 + by + hy
        head = ellipse_mask(C, C, (hx + 3, hyy, hx + 12, hyy + 9))
        snout = poly_mask(C, C, [(hx - 1, hyy + 5), (hx + 5, hyy + 3), (hx + 6, hyy + 8), (hx, hyy + 8)])
        ear = poly_mask(C, C, [(hx + 6, hyy + 2), (hx + 8, hyy - 2), (hx + 10, hyy + 2)])
        fig.add(ear, back, "ear", radius=1.0)
        fig.add(head | snout, fur, "head", radius=2.2)
        fig.add_fixed(R(hx + 7, hyy + 1, hx + 8, hyy + 1), "leath_d", 1, "ear")
        fig.add_fixed(R(hx - 1, hyy + 5, hx, hyy + 5), "ink", 0, "nose")
        if closed:
            fig.add_fixed(R(hx + 5, hyy + 4, hx + 6, hyy + 4), "ink", 0, "eye")
        else:
            fig.add_fixed(R(hx + 5, hyy + 4, hx + 5, hyy + 4), *eye_m, "eye")
            fig.add_fixed(R(hx + 6, hyy + 4, hx + 6, hyy + 4), "ink", 0, "eye")
        if mouth:
            fig.add_fixed(R(hx, hyy + 7, hx + 4, hyy + 8), "verm", 1, "mouth")
            fig.add_fixed(R(hx + 1, hyy + 7, hx + 1, hyy + 7) | R(hx + 3, hyy + 8, hx + 3, hyy + 8), "white", 5, "mouth")
        else:
            fig.add_fixed(R(hx + 1, hyy + 7, hx + 4, hyy + 7), "leath_d", 1, "mouth")
        if action == "attack" and f == 1:
            add_swoosh(fig, (hx + 2, hyy + 6), 180, 5)
        return fig
    # 正面／背面
    by = 1 if (action == "idle" and f == 1) or (action == "walk" and f in (1, 3)) else 0
    lift = [0, 0]
    if action == "walk":
        lift = [[0, 0], [2, 0], [0, 0], [0, 2]][f]
    hy = 0
    mouth = False
    if action == "attack":
        by, hy, mouth = [(2, 2, False), (0, 3, True), (1, 2, True), (0, 0, False)][f]
    if action == "hurt":
        by, hy = -1, -2
    if d == "up":
        fig.add(ellipse_mask(C, C, (8, 13 + by, 23, 26 + by)), fur, "body", radius=3)
        fig.add(ellipse_mask(C, C, (10, 13 + by, 21, 18 + by)), back, "body", radius=1.5)
        legs([10, 20], 23 + by, lift, "legB")
        fig.add(poly_mask(C, C, [(14, 20 + by), (17, 20 + by), (18, 29 + by), (16, 30), (13, 28 + by)]), fur, "tail", radius=1.5)
        head = ellipse_mask(C, C, (10, 6 + by + hy, 21, 15 + by + hy))
        for ex in (10, 18):
            fig.add(poly_mask(C, C, [(ex, 9 + by + hy), (ex + 1, 3 + by + hy), (ex + 3, 8 + by + hy)]), back, "ear", radius=1.0)
        fig.add(head, back, "head", radius=2.5)
        return fig
    # down（正面）
    fig.add(ellipse_mask(C, C, (10, 15 + by, 21, 26 + by)), fur, "body", radius=3)
    legs([11, 19], 24 + by, lift, "legF")
    fig.add(ellipse_mask(C, C, (13, 18 + by, 18, 26 + by)), belly, "chest", radius=2, base=2)
    hyy = 7 + by + hy
    for ex in (9, 19):
        fig.add(poly_mask(C, C, [(ex, hyy + 4), (ex + 1, hyy - 2), (ex + 4, hyy + 3)]), back, "ear", radius=1.0)
    head = ellipse_mask(C, C, (9, hyy + 1, 22, hyy + 11))
    fig.add(head, fur, "head", radius=2.8)
    fig.add(poly_mask(C, C, [(13, hyy + 7), (18, hyy + 7), (17, hyy + 12), (14, hyy + 12)]), belly, "snout", radius=1.5, base=3)
    fig.add_fixed(R(15, hyy + 8, 16, hyy + 8), "ink", 0, "nose")
    if closed:
        fig.add_fixed(R(11, hyy + 6, 13, hyy + 6) | R(18, hyy + 6, 20, hyy + 6), "ink", 0, "eye")
    else:
        fig.add_fixed(R(12, hyy + 5, 12, hyy + 6) | R(19, hyy + 5, 19, hyy + 6), "ink", 0, "eye")
        fig.add_fixed(R(13, hyy + 6, 13, hyy + 6) | R(18, hyy + 6, 18, hyy + 6), *eye_m, "eye")
    if mouth:
        fig.add_fixed(R(14, hyy + 10, 17, hyy + 12), "verm", 1, "mouth")
        fig.add_fixed(R(14, hyy + 10, 14, hyy + 10) | R(17, hyy + 10, 17, hyy + 10), "white", 5, "mouth")
    return fig


def wolf_knockdown(spec):
    fig = wolf(spec, "left", {}, "down", 0)
    fig = Figure(C, C)
    fur = "hemp"
    fig.add(poly_mask(C, C, [(24, 24), (29, 26), (30, 29), (25, 28)]), fur, "tail", radius=1.4)
    body = ellipse_mask(C, C, (8, 21, 26, 30))
    fig.add(body, fur, "body", radius=3)
    fig.add(ellipse_mask(C, C, (10, 21, 24, 24)) & body, "leather", "body", radius=1.5)
    for x in (12, 15, 19, 22):
        fig.add(R(x, 28, x + 3, 29), fur, "leg", radius=1.0, base=2)
    head = ellipse_mask(C, C, (2, 22, 11, 30))
    fig.add(poly_mask(C, C, [(6, 23), (4, 19), (9, 22)]), "leather", "ear", radius=1.0)
    fig.add(head | poly_mask(C, C, [(0, 26), (4, 25), (4, 29), (1, 29)]), fur, "head", radius=2.2)
    fig.add_fixed(R(4, 25, 6, 25), "ink", 0, "eye")
    fig.add_fixed(R(0, 26, 0, 26), "ink", 0, "nose")
    return fig


SPECS = {
    "disciple_m": disciple("m"),
    "disciple_f": disciple("f"),
    "shen_hanzhou": dict(hair=HAIR_SHEN, hair_mat="hair_k", head_keys=SHEN_KEYS, top="azure_d", pants="azure_d",
                         shoes="cloth_kd", belt="cloth_kd", robe=3, weapon="sword", torso_extra=[shen_vest]),
    "horse_bandit": dict(hair=HAIR_HORSE, hair_mat="hair_k", head_keys=HORSE_KEYS, skin="skin_mid", top="leather",
                         sleeve="cloth_k", pants="cloth_kd", shoes="leath_d", belt="verm", weapon="saber",
                         shins="hemp_d"),
    "drunkard": dict(hair=HAIR_DRUNK, hair_mat="hair_w", head_keys=DRUNK_KEYS, skin="skin_mid", top="cloth_k",
                     pants="hemp_d", shoes="leath_d", belt="hemp", belly=1, weapon="fist",
                     torso_extra=[drunk_chest], post=[drunk_jug]),
    "thug": dict(hair=HAIR_THUG, hair_mat="hair_k", head_keys=THUG_KEYS, skin="skin_mid", top="cloth_kd",
                 sleeve="skin_mid", pants="hemp_d", shoes="cloth_kd", belt="bamboo", wide=1, weapon="fist"),
    "bandit_chief": dict(hair=HAIR_CHIEF, hair_mat="hair_k", head_keys=CHIEF_KEYS, skin="skin_tan", top="leath_d",
                         sleeve="leath_d", pants="cloth_kd", shoes="leath_d", belt="verm", wide=1, weapon="twin",
                         torso_extra=[chief_mantle], bracer="iron"),
    "sand_wolf": dict(builder=wolf, knockdown=wolf_knockdown, weapon=None, hair={}),
    "pei_jiuniang": dict(hair=HAIR_PEI, hair_mat="hair_k", head_keys=PEI_KEYS, skin="skin_mid", top="ochre",
                         pants="leath_d", shoes="leath_d", belt="leath_d", torso_extra=[pei_apron], attack=False),
    "lei_zhenyue": dict(hair=HAIR_LEI, hair_mat="hair_k", head_keys=LEI_KEYS, skin="skin_mid", top="leather",
                        pants="cloth_k", shoes="leath_d", belt="leath_d", wide=1, bracer="iron",
                        torso_extra=[lei_pauldrons], attack=False),
}


def main(argv):
    prev = None
    if "--preview" in argv:
        prev = argv[argv.index("--preview") + 1]
        argv = [a for a in argv if a not in ("--preview", prev)]
    names = argv or list(SPECS)
    os.makedirs(OUT, exist_ok=True)
    for name in names:
        img = sheet(SPECS[name])
        img.save(os.path.join(OUT, f"{name}.png"))
        if prev:
            bg = Image.new("RGBA", img.size, (201, 184, 150, 255))
            bg.alpha_composite(img)
            upscale(bg, 4).save(os.path.join(prev, f"sp_{name}.png"))
    write_manifest()


def write_manifest():
    ids = sorted(f[:-4] for f in os.listdir(OUT) if f.endswith(".png"))
    entries = {}
    for i in ids:
        spec = SPECS.get(i, {})
        cell = spec.get("cell", C)
        full = spec.get("attack", True)
        entries[i] = {
            "file": f"{i}.png", "cell": cell, "columns": 4,
            "rows": ROWS if full else ROWS[:4] + [None] * 5 + ["idle_down"],
            "frames": {"walk": 4, "attack": 4 if full else 0, "hurt": 1 if full else 0,
                       "idle": 3, "knockdown": 1 if full else 0},
            "fps": {"walk": 6, "attack": 10, "idle": 3},
            "anchor": [cell // 2, cell - 2],
            "facing_note": "右向列為左向列的鏡像後重新打光；過招玩家用 right、敵人用 left。",
        }
    man = {"cell": C, "layout": "4 欄 × 10 列；列順序見 rows（下、左、右、上）",
           "rows": ROWS, "fps": {"walk": 6, "attack": 10, "idle": 3},
           "anchor": [C // 2, C - 2], "anchor_note": "腳底點（格內座標，腳底在格底往上 1 px）",
           "sprites": entries}
    json.dump(man, open(os.path.join(OUT, "manifest.json"), "w"), ensure_ascii=False, indent=1)


if __name__ == "__main__":
    main(sys.argv[1:])
