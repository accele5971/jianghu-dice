#!/usr/bin/env python3
"""重建全部場景美術：背景、事件插圖、動態圖層、manifest 與總覽表。

用法：python3 tools/art/bg_build_all.py
（設環境變數 BG_PREVIEW_DIR=<資料夾> 可另存 4 倍放大預覽。）
輸出：assets/bg/*.png、assets/cg/*.png、assets/fx/*.png、三個資料夾的 manifest.json、docs/dev/art_bg_sheet.png。
"""
import json, os, sys, random
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from bg_lib import *
import bg_inn_exterior, bg_inn_interior, bg_duel, bg_title, bg_cg, bg_loc, bg_fx

SEASONS = bg_inn_exterior.SEASONS


def build_images():
    bg_inn_exterior.main()
    bg_inn_interior.main()
    bg_duel.main()
    bg_title.render().save("assets/bg/title.png")
    bg_cg.render().save("assets/cg/act1_ch06.png")
    bg_loc.main()
    bg_fx.main()


def bg_manifest():
    files = {}
    ext_anchor = {
        "ground_y": bg_inn_exterior.GROUND_Y,
        "door": [60, 82, 25, 22],
        "plaque_text": [54, 79, 37, 4],
        "lanterns": [list(p) for p in bg_inn_exterior.LANTERNS],
        "chimney_smoke": [106, 18],
        "guest_area": [44, 110, 92, 26],
        "facility_slots": [[138, 112], [150, 104], [6, 104], [24, 112], [118, 120]],
    }
    for s in SEASONS:
        for t in ("day", "night"):
            files[f"inn_exterior_{s}_{t}.png"] = {
                "size": [180, 140], "kind": "inn_exterior", "season": s, "time": t, "inn_level": 1,
                "lut": f"{s}_{t}", "anchors": ext_anchor,
                "fx": (["snow_far", "snow_near"] if s == "winter" else (["leaves"] if s == "autumn" else []))
                + (["lantern@lanterns"] if t == "night" else []),
            }
    for t in ("day", "night"):
        files[f"inn_interior_{t}.png"] = {
            "size": [180, 140], "kind": "inn_interior", "time": t,
            "anchors": {"floor_y": 84, "stand_area": [64, 100, 60, 34],
                        "candles": [[x - 2, y - 3] for (x, y) in bg_inn_interior.CANDLES],
                        "lantern": list(bg_inn_interior.LANTERN), "counter": [98, 64, 72, 37],
                        "stairs_top": [27, 18], "kitchen_door": [76, 34, 24, 50]},
            "fx": ["candle@candles", "lantern@lantern"] if t == "night" else [],
        }
    duel_info = {
        "desert": 60, "river": 60, "town": 56, "mountain_road": 58, "ruins": 58, "canyon": 60, "inn": 56,
    }
    for k, gy in duel_info.items():
        files[f"duel_{k}.png"] = {
            "size": [180, 100], "kind": "duel", "terrain": k, "horizon_y": gy,
            "anchors": {"stand_line_y": 80, "far_stand_y": max(gy + 4, 64), "clear_ground": [56, 66, 68, 34]},
            "fx": (["lantern@[[46,22],[126,22]]"] if k == "inn" else []),
            "time": "night" if k == "inn" else ("dusk" if k in ("ruins", "canyon") else "day"),
        }
    files["title.png"] = {"size": [180, 320], "kind": "title",
                          "anchors": {"title_safe": [0, 0, 180, 110], "menu_safe": [0, 262, 180, 58],
                                      "moon": [54, 132], "inn_lights": [96, 222, 32, 15]},
                          "fx": ["snow_far"]}
    for lid in bg_loc.IDS:
        files[f"loc_{lid}.png"] = {"size": [180, 140], "kind": "location", "location_id": lid}
    luts = {}
    for s in SEASONS:
        luts[f"{s}_day"] = compose_lut(LUT_SEASON_DAY[s])
        luts[f"{s}_night"] = compose_lut(LUT_SEASON_DAY[s], LUT_NIGHT, LUT_SEASON_NIGHT[s])
    luts["lamp"] = compose_lut(LUT_LAMP)
    luts["lamp_dim"] = compose_lut(LUT_LAMP_DIM)
    luts["indoor_night"] = compose_lut(LUT_INDOOR_NIGHT)
    luts = {k: {a: b for a, b in v.items() if a != b} for k, v in luts.items()}
    out = {
        "_doc": "場景背景（docs/dev/art_bg.md）。anchors 座標為原生像素 [x, y] 或 [x, y, w, h]。"
                "luts：調色盤置換表（只列有變動的色，色名 k=ink p=paper v=vermilion a=azurite g=gamboge "
                "w=wood b=bamboo s=skin d=dusk + 色階序號，對應 assets/palette/main48.json）；"
                "介面可對任一 *_day 圖套用對應 LUT 得到季節／夜晚版本（例如 duel_* 只有一張，需要季節感時套 <season>_day）。"
                "fx：建議疊加的動態圖層（assets/fx/manifest.json），name@anchor 表示蓋在該錨點。",
        "palette": "assets/palette/main48.json",
        "names": NAMES,
        "files": files,
        "luts": luts,
    }
    json.dump(out, open(os.path.join(ROOT, "assets/bg/manifest.json"), "w"), ensure_ascii=False, indent=1)


def cg_manifest():
    out = {"_doc": "事件插圖（docs/dev/art_bg.md）。檔名 = Ink knot 名稱。",
           "files": {"act1_ch06.png": {"size": [180, 140], "knot": "act1_ch06", "title": "鏢隊過境",
                                       "season": "spring", "time": "dusk"}}}
    json.dump(out, open(os.path.join(ROOT, "assets/cg/manifest.json"), "w"), ensure_ascii=False, indent=1)


def fx_manifest():
    out = {
        "_doc": "動態圖層（docs/dev/art_bg.md）。tileable 圖層：介面以 scroll（px/秒，原生解析度）持續捲動貼圖、"
                "以 fps 輪播格數；sprite 圖層：以左上角對齊背景 manifest 的錨點（anchor_offset 為相對錨點的偏移）。",
        "anims": {
            "snow_far": {"frames": 4, "size": [180, 140], "fps": 3, "tileable": True, "scroll": [-2, 10], "loop": True},
            "snow_near": {"frames": 4, "size": [180, 140], "fps": 4, "tileable": True, "scroll": [-5, 24], "loop": True},
            "leaves": {"frames": 4, "size": [180, 140], "fps": 4, "tileable": True, "scroll": [-8, 14], "loop": True},
            "candle": {"frames": 4, "size": [5, 6], "fps": 6, "loop": True, "anchor_offset": [0, 0],
                       "note": "蓋在背景 anchors.candles；第 0 格與背景靜態燭火相同"},
            "lantern": {"frames": 4, "size": [5, 8], "fps": 4, "loop": True, "anchor_offset": [0, 0],
                        "note": "蓋在背景 anchors.lanterns（左上角）；只在夜晚版本使用"},
            "slash": {"frames": 3, "size": [32, 24], "fps": 12, "loop": False,
                      "note": "過招出招時疊在出招者前方，朝右；朝左時水平翻轉"},
        },
        "files": sorted(f for f in os.listdir(os.path.join(ROOT, "assets/fx")) if f.endswith(".png")),
    }
    json.dump(out, open(os.path.join(ROOT, "assets/fx/manifest.json"), "w"), ensure_ascii=False, indent=1)


def sheet():
    from PIL import Image
    paths = []
    for s in SEASONS:
        for t in ("day", "night"):
            paths.append(f"assets/bg/inn_exterior_{s}_{t}.png")
    paths += [f"assets/bg/inn_interior_{t}.png" for t in ("day", "night")]
    paths += ["assets/cg/act1_ch06.png"]
    paths += [f"assets/bg/loc_{l}.png" for l in bg_loc.IDS]
    paths += [f"assets/bg/duel_{t}.png" for t in bg_duel.TERRAINS]
    full = [os.path.join(ROOT, p) for p in paths]
    # 兩欄：左側 180×140 / 180×100 的網格，右側直式標題
    scale, pad = 2, 6
    ims = [Image.open(p).convert("RGBA") for p in full]
    cols = 4
    cw, ch = 180 * scale, 140 * scale
    rows = (len(ims) + cols - 1) // cols
    title = Image.open(os.path.join(ROOT, "assets/bg/title.png")).convert("RGBA")
    tw, th = title.width * scale, title.height * scale
    Wd = cols * (cw + pad) + pad + tw + pad
    Hd = max(rows * (ch + pad) + pad, th + 2 * pad) + 0
    # fx 條
    fx_dir = os.path.join(ROOT, "assets/fx")
    small = sorted(f for f in os.listdir(fx_dir) if f.startswith(("candle", "lantern", "slash")))
    fx_h = 24 * 4 + 2 * pad
    sheet = Image.new("RGBA", (Wd, Hd + fx_h), RGB[ci("k1")] + (255,))
    for i, im in enumerate(ims):
        x = pad + (i % cols) * (cw + pad)
        y = pad + (i // cols) * (ch + pad)
        sheet.alpha_composite(im.resize((im.width * scale, im.height * scale), Image.NEAREST), (x, y))
    sheet.alpha_composite(title.resize((tw, th), Image.NEAREST), (Wd - tw - pad, pad))
    x = pad
    y = Hd + pad
    snow = Image.open(os.path.join(fx_dir, "snow_near_0.png"))
    snowf = Image.open(os.path.join(fx_dir, "snow_far_0.png"))
    tile = Image.new("RGBA", (180, 48), RGB[ci("a1")] + (255,))
    tile.alpha_composite(snowf.crop((0, 0, 180, 48))); tile.alpha_composite(snow.crop((0, 0, 180, 48)))
    leaves = Image.open(os.path.join(fx_dir, "leaves_0.png")).crop((0, 0, 180, 48))
    tile2 = Image.new("RGBA", (180, 48), RGB[ci("p2")] + (255,)); tile2.alpha_composite(leaves)
    for t in (tile, tile2):
        sheet.alpha_composite(t.resize((360, 96), Image.NEAREST), (x, y)); x += 360 + pad
    for f in small:
        im = Image.open(os.path.join(fx_dir, f)).convert("RGBA")
        k = 4 if im.width < 20 else 3
        sheet.alpha_composite(im.resize((im.width * k, im.height * k), Image.NEAREST), (x, y))
        x += im.width * k + pad
    sheet.save(os.path.join(ROOT, "docs/dev/art_bg_sheet.png"))


if __name__ == "__main__":
    os.chdir(ROOT)
    build_images()
    bg_manifest(); cg_manifest(); fx_manifest()
    sheet()
    print("ok")
