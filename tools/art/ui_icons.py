#!/usr/bin/env python3
"""12×12 圖示：六項資質、銀兩、疲勞、心境、四季、11 種功課（data/activities.json）-> assets/ui/icon_<id>.png
用法：python3 tools/art/ui_icons.py

每個圖示以 10×10 內的填色圖樣描繪（ASCII，字元對照 ui_lib.KEY），
再由 selout() 自動加 1 px 選擇性描邊（光源左上）。
"""
from PIL import Image

from ui_lib import CLEAR, from_ascii, selout, save, update_manifest

ICONS = {
    # ---- 資質 ----
    # 根骨：雪頂的山（穩如山）
    "attr_constitution": [
        "....w.....",
        "...wP5....",
        "..wP455...",
        "..5444554.",
        ".544434455",
        ".54433344.",
        "5443333344",
        "4433333334",
    ],
    # 內力：石青氣旋
    "attr_inner_power": [
        "...dCCC...",
        "..dC..cC..",
        ".dC.dd.cB.",
        ".C.dCCc.B.",
        ".C.C..B.B.",
        ".c.cc.B.B.",
        ".cB..BB.B.",
        "..cBBB..B.",
        "......BB..",
    ],
    # 身法：燕子（燕歸）
    "attr_agility": [
        "2.........",
        ".21.......",
        "..211.....",
        "...2111...",
        "..33211wP.",
        ".3...2111.",
        "3......11.",
        ".......1..",
    ],
    # 悟性：油燈
    "attr_insight": [
        "....x.....",
        "...xZ.....",
        "...Zz.....",
        "....z.....",
        "..MMMMMM..",
        "...mmmm...",
        "....mm....",
        "...MMmm...",
        "..mmmmmm..",
    ],
    # 膽識：朱紅令旗
    "attr_courage": [
        "z.........",
        "MeOOOOo...",
        "MOOOOOo...",
        "MOOxOOoo..",
        "MOOOOoo...",
        "MOoooo....",
        "M.........",
        "M.........",
        "M.........",
        "m.........",
    ],
    # 魅力：梅花
    "attr_charm": [
        "...eO.....",
        "..eOOo.eo.",
        ".eOOo.eOOo",
        "..Oo.zOOo.",
        ".eO.zxz...",
        "eOOo.z.eO.",
        ".OOo.eOOo.",
        "..o..OOo..",
        "......o...",
    ],
    # ---- 資源與狀態 ----
    # 銀兩：元寶
    "silver": [
        "...7766...",
        "..776665..",
        "77.7665.65",
        "776.66.665",
        ".77666665.",
        "..665554..",
    ],
    # 疲勞：汗珠
    "fatigue": [
        "....d.....",
        "...dC.....",
        "...dCc....",
        "..dCCc....",
        ".dwCCcB...",
        ".dwCCcB...",
        ".dCCccB...",
        "..CccB....",
        "...BB.....",
    ],
    # 心境：微笑的臉
    "mood": [
        "..uTTTT...",
        ".uTTTTTt..",
        "uTTTTTTTt.",
        "uT1TTT1Tt.",
        "uTTTTTTTt.",
        "TTOTTTOTt.",
        "TTT111TTt.",
        ".TTTTTTt..",
        "..ttttt...",
    ],
    # ---- 四季 ----
    "season_winter": [
        "....w.....",
        ".d..w..d..",
        "..d.w.d...",
        "...dCd....",
        "wwwCdCwww.",
        "...dCd....",
        "..d.w.d...",
        ".d..w..d..",
        "....w.....",
    ],
    "season_spring": [
        "...uu.....",
        "..ueeu....",
        ".uu.eeuu..",
        "uee.z.eeu.",
        "uee.zx.eu.",
        ".uu.z.uu..",
        "..ueeu....",
        "...uu...J.",
        ".......JJ.",
        "......J...",
    ],
    "season_summer": [
        "....z.....",
        ".z..x..z..",
        "..xZZZx...",
        "..ZxxZz...",
        "zxZxZZzxz.",
        "..ZZZzz...",
        "..xzzzx...",
        ".z..x..z..",
        "....z.....",
    ],
    "season_autumn": [
        "....O.....",
        ".O.OeO.O..",
        ".OOeOOOO..",
        "OeOOOOOOO.",
        ".OOOzOOO..",
        "..OOzOO...",
        "OOOOzOOOO.",
        ".oo.z.oo..",
        "....z.....",
        "....m.....",
    ],
    # ---- 功課（data/activities.json 的 id）----
    # 練功（資質）：石鎖
    "act_train_attr": [
        "...6666...",
        "..6....5..",
        "..6....5..",
        ".66666655.",
        "6766666554",
        "6666665554",
        "6666655544",
        ".55555444.",
    ],
    # 練功（武學）：劍與朱穗
    "act_train_art": [
        ".........7",
        "........76",
        ".......76.",
        "......76..",
        ".....76...",
        "..z.76....",
        "...zz.....",
        "..oZz.....",
        ".oo..z....",
        "oo........",
    ],
    # 師父指點：摺扇
    "act_master_guidance": [
        "wwPwPwPwP.",
        "wwPwPwPwP.",
        ".wPwPwPw..",
        ".wPwPwPw..",
        "..wPwPw...",
        "..m.m.m...",
        "...mmm....",
        "....m.....",
        "...oo.....",
    ],
    # 讀書：線裝書
    "act_study": [
        "..BBBBBBB.",
        ".BcccccBB.",
        ".Bc.ww.Bw.",
        ".Bc.ww.Bw.",
        ".BcccccBw.",
        ".BcccccBw.",
        ".BcccccBw.",
        ".BBBBBBBw.",
        "..PPPPPPP.",
    ],
    # 靜坐：蓮花
    "act_meditate": [
        "....e.....",
        "...eOo....",
        ".e.eOo.e..",
        ".eOeOoOo..",
        "..eOOOo...",
        "eOOeOoOOo.",
        ".jjjjjjj..",
        "..HHHHH...",
    ],
    # 休息：彎月
    "act_rest": [
        "...xZZ....",
        "..xZz.....",
        ".xZz......",
        ".xZ.......",
        ".xZ.......",
        ".xZz....z.",
        "..xZz..zz.",
        "...ZZzzz..",
        ".....zz...",
    ],
    # 打雜：掃帚
    "act_chores": [
        "........M.",
        ".......M..",
        "......M...",
        ".....M....",
        "....mzm...",
        "...zZzz...",
        "..zZzzz...",
        ".zZzzzy...",
        "zZzzzy....",
        ".zzyy.....",
    ],
    # 外出結交：酒罈與杯
    "act_socialize": [
        "..oOo.....",
        "..MMM.....",
        ".MLlMm....",
        "MLlwwMm...",
        "MlwoowM...",
        "MlwoowM.66",
        ".MllMm.676",
        "..mmm...6.",
    ],
    # 掌勺：冒熱氣的鍋
    "act_cook": [
        "..w...w...",
        "...w...w..",
        "..w...w...",
        "..........",
        "3444444443",
        ".3555554..",
        ".3444443..",
        "..33333...",
    ],
    # 對練：交叉的木棍
    "act_spar": [
        "L........L",
        ".L......L.",
        "..L....l..",
        "...l..l...",
        "....ll....",
        "....ll....",
        "...m..m...",
        "..m....m..",
        ".m......m.",
        "m........m",
    ],
    # 抓藥：藥草與根
    "act_herbalism": [
        "....J.....",
        "..gJJ.gJ..",
        ".gJJ.gJJ..",
        "..JjgJj...",
        "....jJ....",
        "...TTt....",
        "..TTtts...",
        "..Tt.ts...",
        ".T....s...",
    ],
}

# 資質 id 對照（ui_kit.ATTR_IDS）
ALIASES = {}


def build():
    manifest = {}
    for name, rows in ICONS.items():
        shape = from_ascii(rows, 10, 10)
        im = Image.new("RGBA", (12, 12), CLEAR)
        # 圖樣垂直置中
        h = len(rows)
        im.alpha_composite(shape, (1, 1 + (10 - h) // 2))
        im = selout(im)
        save(im, "icon_%s.png" % name, manifest)
    update_manifest(manifest)
    print("ui_icons: %d icons" % len(manifest))


if __name__ == "__main__":
    build()
