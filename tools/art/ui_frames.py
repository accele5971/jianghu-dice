#!/usr/bin/env python3
"""九宮格框、按鈕各狀態、數值條、名牌、前進游標、選項高亮框 -> assets/ui/。
用法：python3 tools/art/ui_frames.py（固定種子，重跑結果相同）

光源左上：框的上／左邊用亮階，下／右邊用暗階（sel-out）。
九宮格的邊與中央在 Godot 以「平鋪」延伸（不拉伸，避免像素大小不一）。
"""
from PIL import Image

from ui_lib import P, CLEAR, from_ascii, selout, save, update_manifest, rng, hex_of

M = {}  # manifest 條目


class Frame:
    def __init__(self, w, h=None):
        self.w, self.h = w, h or w
        self.im = Image.new("RGBA", (self.w, self.h), CLEAR)

    def put(self, x, y, c):
        if 0 <= x < self.w and 0 <= y < self.h:
            self.im.putpixel((x, y), c if c is not None else CLEAR)

    def get(self, x, y):
        return self.im.getpixel((x, y))

    def ring(self, i, tl, br):
        """第 i 圈：上、左邊用 tl，下、右邊用 br。"""
        w, h = self.w, self.h
        for x in range(i, w - i):
            self.put(x, i, tl)
            self.put(x, h - 1 - i, br)
        for y in range(i, h - i):
            self.put(i, y, tl)
            self.put(w - 1 - i, y, br)
        # 右上與左下的角點各屬一邊：右上算上邊、左下算左邊
        self.put(w - 1 - i, i, tl)
        self.put(i, h - 1 - i, tl)

    def profile(self, tl, br):
        for i, (a, b) in enumerate(zip(tl, br)):
            self.ring(i, a, b)

    def fill(self, inset, c):
        for y in range(inset, self.h - inset):
            for x in range(inset, self.w - inset):
                self.put(x, y, c)

    def round_corners(self, outer_color_tl, outer_color_br):
        """外圈的四個角挖掉，向內補一點，形成 1 px 圓角。"""
        w, h = self.w, self.h
        for (x, y) in ((0, 0), (w - 1, 0), (0, h - 1), (w - 1, h - 1)):
            self.put(x, y, None)
        self.put(1, 1, outer_color_tl)
        self.put(w - 2, 1, outer_color_tl)
        self.put(1, h - 2, outer_color_tl)
        self.put(w - 2, h - 2, outer_color_br)

    def stamp_corners(self, rows, ox, oy, shadow=None):
        """角飾：rows 為左上角圖樣，鏡射到四角；shadow 為右下方 1 px 的陰影色（統一光源）。"""
        pat = from_ascii(rows)
        pw, ph = pat.size
        for fx in (False, True):
            for fy in (False, True):
                cells = []
                for y in range(ph):
                    for x in range(pw):
                        c = pat.getpixel((x, y))
                        if c[3] == 0:
                            continue
                        X = ox + x if not fx else self.w - 1 - ox - x
                        Y = oy + y if not fy else self.h - 1 - oy - y
                        cells.append((X, Y, c))
                if shadow is not None:
                    occupied = {(X, Y) for X, Y, _ in cells}
                    for X, Y, _ in cells:
                        if (X + 1, Y + 1) not in occupied:
                            self.put(X + 1, Y + 1, shadow)
                for X, Y, c in cells:
                    self.put(X, Y, c)

    def speckle(self, inset, colors, density, seed, region=None):
        """在 inset 內的區域隨機灑點（纖維、木紋、印泥斑駁）。"""
        r = rng(seed)
        x0, y0, x1, y1 = region or (inset, inset, self.w - inset, self.h - inset)
        for y in range(y0, y1):
            for x in range(x0, x1):
                if r.random() < density:
                    self.put(x, y, r.choice(colors))


def emit(fr, name, margin, content, tile=True, text=None, **extra):
    meta = {"margin": margin, "content": content, "tile": tile}
    if text is not None:
        meta["text"] = hex_of(text)
    meta.update(extra)
    save(fr.im, name, M, **meta)


# --------------------------------------------------------------------------- #
# 面板
# --------------------------------------------------------------------------- #

def panel_paper():
    """宣紙面板：墨線外框（乾筆斷續）、內側淺褐細欄線、四角雲頭角飾、紙纖維。"""
    f = Frame(24)
    f.profile([P("ink", 2), P("paper", 4), P("paper", 3), P("paper", 1)],
              [P("ink", 0), P("paper", 1), P("paper", 3), P("paper", 1)])
    f.fill(4, P("paper", 3))
    f.speckle(4, [P("paper", 4), P("paper", 2)], 0.06, 11)
    # 乾筆：上、左外框偶有淡墨
    r = rng(12)
    for x in range(6, 18):
        if r.random() < 0.25:
            f.put(x, 0, P("ink", 3))
    for y in range(6, 18):
        if r.random() < 0.25:
            f.put(0, y, P("ink", 3))
    f.round_corners(P("ink", 2), P("ink", 0))
    # 雲頭角飾（墨），壓在內欄線轉角
    f.stamp_corners([
        "22.",
        "2..",
        "...",
    ], 2, 2, shadow=None)
    f.stamp_corners(["3"], 3, 3)
    emit(f, "panel_paper.png", [6, 6, 6, 6], [4, 3, 4, 3])


def panel_paper_old():
    """舊紙面板（次要資訊區）：較深的紙色、淡墨外框。"""
    f = Frame(24)
    f.profile([P("ink", 3), P("paper", 3), P("paper", 2)],
              [P("ink", 1), P("paper", 0), P("paper", 2)])
    f.fill(3, P("paper", 2))
    f.speckle(3, [P("paper", 1), P("paper", 3)], 0.05, 21)
    f.round_corners(P("ink", 3), P("ink", 1))
    emit(f, "panel_paper_old.png", [5, 5, 5, 5], [4, 3, 4, 3])


def panel_ink():
    """墨色面板（標題列、名牌底、提示）：墨底淡墨斑、金點角飾。"""
    f = Frame(16)
    f.profile([P("ink", 0), P("ink", 3), P("ink", 1)],
              [P("ink", 0), P("ink", 0), P("ink", 1)])
    f.fill(2, P("ink", 1))
    f.speckle(2, [P("ink", 2)], 0.08, 31)
    f.stamp_corners(["z"], 2, 2)
    emit(f, "panel_ink.png", [4, 4, 4, 4], [4, 2, 4, 2])


def panel_wood():
    """木框（客棧畫面）：木紋框、黃銅包角與鉚釘、內襯宣紙。"""
    f = Frame(28)
    f.profile([P("wood", 0), P("wood", 4), P("wood", 3), P("wood", 3), P("wood", 0), P("paper", 3)],
              [P("wood", 0), P("wood", 1), P("wood", 2), P("wood", 2), P("wood", 3), P("paper", 3)])
    f.fill(5, P("paper", 3))
    f.speckle(5, [P("paper", 4), P("paper", 2)], 0.05, 41)
    # 木紋：沿邊方向的短線
    r = rng(42)
    for _ in range(10):
        x = r.randrange(6, 22)
        y = r.choice([2, 3, 24, 25])
        for k in range(r.randrange(2, 5)):
            f.put(min(21, x + k), y, P("wood", 2) if y < 10 else P("wood", 1))
        yy = r.randrange(6, 22)
        xx = r.choice([2, 3, 24, 25])
        for k in range(r.randrange(2, 5)):
            f.put(xx, min(21, yy + k), P("wood", 2) if xx < 10 else P("wood", 1))
    f.round_corners(P("wood", 0), P("wood", 0))
    # 黃銅包角
    f.stamp_corners([
        ".zzzz",
        "zxZZ.",
        "zZy..",
        "zZ...",
        "z....",
    ], 1, 1, shadow=P("wood", 1))
    emit(f, "panel_wood.png", [7, 7, 7, 7], [5, 4, 5, 4])


def panel_dialogue():
    """文字框：濃墨雙線框（外粗內細）、乾筆飛白、四角捲雲紋與一點朱。"""
    f = Frame(32)
    f.profile([P("ink", 1), P("ink", 2), P("paper", 4), P("paper", 3), P("paper", 1)],
              [P("ink", 0), P("ink", 0), P("paper", 2), P("paper", 3), P("paper", 1)])
    f.fill(5, P("paper", 4))
    f.speckle(5, [P("paper", 3)], 0.07, 51)
    # 飛白：粗框中偶爾露出紙色
    r = rng(52)
    for x in range(9, 23):
        if r.random() < 0.22:
            f.put(x, 1, P("ink", 4))
        if r.random() < 0.12:
            f.put(x, 30, P("ink", 2))
    for y in range(9, 23):
        if r.random() < 0.22:
            f.put(1, y, P("ink", 4))
    f.round_corners(P("ink", 1), P("ink", 0))
    # 捲雲紋角飾
    f.stamp_corners([
        "1111..",
        "1..1..",
        "1.11..",
        "1.....",
        "......",
        "......",
    ], 4, 4)
    f.stamp_corners(["o"], 6, 6)
    emit(f, "panel_dialogue.png", [8, 8, 8, 8], [7, 5, 7, 4])


# --------------------------------------------------------------------------- #
# 按鈕（normal / hover / pressed / disabled）
# --------------------------------------------------------------------------- #

def _btn(name, face, hl, sh, outline_tl, outline_br, lip=None, speck=None, seed=0, rounded=True, inner=None,
         text=None, pressed=False):
    f = Frame(16)
    tl = [outline_tl, hl, face]
    br = [outline_br, sh if lip is None else lip, face]
    f.profile(tl, br)
    f.fill(2, face)
    if lip is not None:      # 底部厚一格（立體感）
        for x in range(2, 14):
            f.put(x, 13, sh)
    if inner is not None:    # 印章白文的細白線
        f.ring(3, inner, inner)
        f.fill(4, face)
        if lip is not None:
            for x in range(2, 14):
                f.put(x, 13, sh)
    if speck:
        f.speckle(1, speck[0], speck[1], seed, region=(1, 1, 15, 15))
    if rounded:
        f.round_corners(outline_tl, outline_br)
    else:                    # 印章：缺角
        for (x, y) in ((0, 0), (15, 0), (0, 15), (15, 15)):
            f.put(x, y, None)
    # 內容邊距：按下時文字下移 1 px
    content = [4, 2, 4, 2] if not pressed else [4, 3, 4, 1]
    if lip is not None and not pressed:
        content = [4, 1, 4, 3]
    emit(f, name, [4, 4, 4, 4], content, text=text)


def buttons():
    ink = P("ink", 1)
    # 宣紙按鈕
    _btn("btn_normal.png", P("paper", 3), P("paper", 4), P("paper", 1), P("ink", 2), P("ink", 0), lip=P("paper", 2),
         speck=([P("paper", 4)], 0.0), text=ink)
    _btn("btn_hover.png", P("gamboge", 4), P("paper", 4), P("gamboge", 2), P("ink", 2), P("ink", 0), lip=P("gamboge", 3),
         text=ink)
    _btn("btn_pressed.png", P("paper", 2), P("paper", 1), P("paper", 3), P("ink", 1), P("ink", 1), text=ink, pressed=True)
    _btn("btn_disabled.png", P("paper", 2), P("paper", 2), P("paper", 2), P("ink", 5), P("ink", 5), text=P("ink", 5))
    # 朱印主按鈕：朱底白文、細白邊線、印泥斑駁、缺角
    v = lambda i: P("vermilion", i)
    _btn("btn_main_normal.png", v(2), v(3), v(1), v(1), v(0), lip=v(1), inner=P("paper", 3),
         speck=([v(1), v(3)], 0.10), seed=61, rounded=False, text=P("paper", 4))
    _btn("btn_main_hover.png", v(3), v(4), v(2), v(1), v(0), lip=v(2), inner=P("paper", 4),
         speck=([v(2), v(4)], 0.10), seed=62, rounded=False, text=P("paper", 4))
    _btn("btn_main_pressed.png", v(1), v(0), v(2), v(0), v(0), inner=P("paper", 2),
         speck=([v(0), v(2)], 0.10), seed=63, rounded=False, text=P("paper", 3), pressed=True)
    _btn("btn_main_disabled.png", P("paper", 2), P("paper", 2), P("paper", 2), P("ink", 5), P("ink", 5),
         inner=P("paper", 1), rounded=False, text=P("ink", 5))
    # 木牌按鈕（客棧畫面）
    w = lambda i: P("wood", i)
    _btn("btn_wood_normal.png", w(3), w(4), w(1), w(0), w(0), lip=w(1), speck=([w(2), w(4)], 0.08), seed=71,
         text=P("paper", 4))
    _btn("btn_wood_hover.png", w(4), w(5), w(2), w(0), w(0), lip=w(2), speck=([w(3), w(5)], 0.08), seed=72,
         text=P("paper", 4))
    _btn("btn_wood_pressed.png", w(2), w(1), w(3), w(0), w(0), speck=([w(1), w(3)], 0.08), seed=73,
         text=P("paper", 3), pressed=True)
    _btn("btn_wood_disabled.png", w(1), w(1), w(1), w(0), w(0), text=P("wood", 3))
    # 卡片（功課、地點、路段）
    _btn("card_normal.png", P("paper", 4), P("paper", 4), P("paper", 2), P("ink", 3), P("ink", 1), text=ink)
    _btn("card_hover.png", P("gamboge", 4), P("paper", 4), P("gamboge", 3), P("gamboge", 1), P("ink", 1), text=ink)
    _btn("card_pressed.png", P("paper", 2), P("paper", 1), P("paper", 3), P("ink", 1), P("ink", 1), text=ink, pressed=True)
    _btn("card_disabled.png", P("paper", 2), P("paper", 2), P("paper", 2), P("ink", 5), P("ink", 5), text=P("ink", 4))


def choice_frames():
    """選項高亮框：藤黃底、朱色角括（「」）；未選中的選項用 card_normal。"""
    f = Frame(16)
    f.profile([P("ink", 1), P("paper", 4), P("gamboge", 4)], [P("ink", 0), P("gamboge", 2), P("gamboge", 4)])
    f.fill(2, P("gamboge", 4))
    f.round_corners(P("ink", 1), P("ink", 0))
    f.stamp_corners([
        "ooo",
        "o..",
        "o..",
    ], 2, 2)
    emit(f, "choice_sel.png", [5, 5, 5, 5], [6, 2, 4, 2], text=P("ink", 0))
    # 選項左側的朱色筆尖指標（6×9）
    im = from_ascii([
        "o.....",
        "Oo....",
        "OOo...",
        "OOOo..",
        "OOOOo.",
        "OOOo..",
        "OOo...",
        "Oo....",
        "o.....",
    ])
    save(selout(im), "choice_mark.png", M)


# --------------------------------------------------------------------------- #
# 數值條、游標、名牌
# --------------------------------------------------------------------------- #

def bars():
    """數值條：墨框凹槽（九宮格 8×7）＋ 2 色調填色與頂部高光（2×5 平鋪）。"""
    f = Frame(8, 7)
    f.profile([P("ink", 1), P("ink", 1)], [P("ink", 0), P("ink", 2)])
    f.fill(1, P("ink", 2))
    for x in range(1, 7):
        f.put(x, 1, P("ink", 1))  # 凹槽上緣陰影
    for (x, y) in ((0, 0), (7, 0), (0, 6), (7, 6)):
        f.put(x, y, None)
    emit(f, "bar_frame.png", [2, 2, 2, 2], [1, 1, 1, 1])
    fills = {
        "red": ("vermilion", [4, 3, 3, 2, 1]),
        "blue": ("azurite", [5, 4, 3, 3, 2]),
        "gold": ("gamboge", [4, 3, 3, 2, 1]),
        "grey": ("ink", [7, 6, 5, 5, 4]),
        "green": ("bamboo", [4, 3, 3, 2, 1]),
        "teal": ("azurite", [4, 3, 2, 2, 1]),
    }
    for name, (ramp, idx) in fills.items():
        im = Image.new("RGBA", (2, 5), CLEAR)
        for y, i in enumerate(idx):
            for x in range(2):
                # 主色與暗階在第 3 列交錯成抖色，過渡較柔
                c = P(ramp, idx[3]) if (y == 2 and x == 1) else P(ramp, i)
                im.putpixel((x, y), c)
        save(im, "bar_fill_%s.png" % name, M, tile=True)


def cursor():
    """前進游標 ▼：藤黃三角、sel-out 描邊，2 格上下跳動。"""
    tri = [
        "xZZZz",
        ".ZZz.",
        "..z..",
    ]
    for n, dy in enumerate((1, 2)):
        im = Image.new("RGBA", (7, 7), CLEAR)
        im.alpha_composite(from_ascii(tri), (1, dy))
        save(selout(im), "cursor_%d.png" % n, M, fps=3)


# 角色代表色（01_人物設定「立繪製作規格」）→ 名牌三色（亮、主、暗）與文字色
NAMEPLATES = {
    "yan_gui": (("gamboge", 4, 3, 2), ("ink", 0), "藤黃"),
    "shen_hanzhou": (("azurite", 3, 2, 1), ("paper", 4), "石青"),
    "xiao_zhengyuan": (("paper", 4, 3, 1), ("gamboge", 1), "月白與金"),
    "ye_tan": (("vermilion", 3, 2, 1), ("paper", 4), "朱紅"),
    "pei_jiuniang": (("wood", 5, 4, 3), ("ink", 0), "赭石"),
    "bai_zhiqiu": (("bamboo", 3, 2, 1), ("paper", 4), "竹青"),
    "lei_zhenyue": (("wood", 3, 2, 1), ("paper", 4), "褐"),
    "lu_qingshan": (("azurite", 5, 4, 3), ("ink", 0), "青綠"),
    "wen_xiaolou": (("ink", 5, 4, 2), ("paper", 4), "墨灰"),
    "default": (("ink", 3, 1, 0), ("paper", 4), "墨（旁白、其他）"),
}


def nameplates():
    for cid, ((ramp, hi, mid, lo), (tr, ti), note) in NAMEPLATES.items():
        f = Frame(16, 16)
        f.profile([P("ink", 0), P(ramp, hi), P(ramp, mid)], [P("ink", 0), P(ramp, lo), P(ramp, mid)])
        f.fill(2, P(ramp, mid))
        f.round_corners(P("ink", 0), P("ink", 0))
        # 左側朱色小籤（名牌標記）
        for y in range(3, 13):
            f.put(2, y, P("vermilion", 2))
            f.put(3, y, P("vermilion", 3) if y < 6 else P("vermilion", 2))
        if cid == "xiao_zhengyuan":  # 月白與金：金邊
            f.ring(1, P("gamboge", 3), P("gamboge", 1))
        emit(f, "nameplate_%s.png" % cid, [5, 4, 4, 4], [7, 1, 4, 1], text=P(tr, ti), color=note)


def background():
    """畫面底紋：宣紙 32×32 可平鋪，稀疏纖維與極淡的簾紋（每 8 列一道）。"""
    f = Frame(32)
    f.fill(0, P("paper", 3))
    r = rng(81)
    for y in range(0, 32, 8):
        for x in range(32):
            if r.random() < 0.18:
                f.put(x, y + 3, P("paper", 2))
    for _ in range(14):  # 短纖維
        x, y = r.randrange(32), r.randrange(32)
        c = r.choice([P("paper", 4), P("paper", 2)])
        for k in range(r.randrange(1, 4)):
            f.put((x + k) % 32, (y + (k // 2)) % 32, c)
    save(f.im, "bg_paper.png", M, tile=True)


def misc():
    """小件：分隔筆畫、滾動條。"""
    # 分隔線：一筆淡墨，兩端收筆（九宮格 16×3，左右 4 px）
    im = from_ascii([
        "..44444444444...",
        ".43333333333334.",
        "..44444444444...",
    ])
    save(im, "sep_brush.png", M, margin=[4, 1, 4, 1], tile=True)
    g = Frame(4, 8)
    g.profile([P("ink", 4)], [P("ink", 2)])
    g.fill(1, P("ink", 3))
    for (x, y) in ((0, 0), (3, 0), (0, 7), (3, 7)):
        g.put(x, y, None)
    emit(g, "scroll_grabber.png", [2, 3, 2, 3], [1, 1, 1, 1])
    t = Frame(4, 8)
    t.fill(0, P("paper", 2))
    for y in range(8):
        t.put(0, y, P("paper", 1))
    emit(t, "scroll_track.png", [1, 1, 1, 1], [1, 1, 1, 1])


if __name__ == "__main__":
    panel_paper()
    panel_paper_old()
    panel_ink()
    panel_wood()
    panel_dialogue()
    buttons()
    choice_frames()
    bars()
    cursor()
    nameplates()
    background()
    misc()
    update_manifest(M)
    print("ui_frames: %d files" % len(M))
