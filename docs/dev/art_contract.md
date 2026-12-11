# 美術素材約定（像素精緻化）

依 `docs/design/00_開發計畫.md`「像素美術風格規範」與 `01_人物設定.md`「立繪製作規格」。

## 共通規則
- 原生解析度 180×320，不變；所有素材以 1 倍像素繪製，由引擎整數放大。
- **只能用主調色盤** `assets/palette/main48.json`（48 色，9 個色階：ink 墨、paper 宣紙、vermilion 朱紅、azurite 石青、gamboge 藤黃、wood 木、bamboo 竹、skin 膚、dusk 暮）。像素只能完全不透明或完全透明。交件前跑 `python3 tools/art/check_palette.py <資料夾>` 必須 OK。
- 風格：「精緻像素、水墨武俠」：靠有限色階、明暗對比、選擇性描邊（sel-out，輪廓依光源左上方變色）、少量有序抖色（dither）營造質感，不堆雜訊。光源統一在左上。
- 全部原創造型；不得模仿任何既有遊戲的角色、美術或介面。
- 素材以 Python（PIL）產生腳本繪製，放在 `tools/art/`，可重跑產出相同結果（固定亂數種子）。輸出 PNG 放 `assets/` 下指定位置。
- 每張圖交件前用 4 倍放大看過（Read 工具可看圖），確認輪廓、比例與可讀性。

## 檔名與尺寸
| 類別 | 路徑 | 尺寸 |
|---|---|---|
| 客棧外景（主畫面） | `assets/bg/inn_exterior_<season>_<day\|night>.png`，season = winter/spring/summer/autumn | 180×140 |
| 客棧內景 | `assets/bg/inn_interior_<day\|night>.png` | 180×140 |
| 標題畫面 | `assets/bg/title.png` | 180×320 |
| 過招場景 | `assets/bg/duel_<terrain>.png`，terrain = desert/river/town/mountain_road/ruins/canyon/inn | 180×100 |
| 地點插圖 | `assets/bg/loc_<location_id>.png`（data/map.json 的 id） | 180×140 |
| 事件插圖 | `assets/cg/<knot>.png`，例如 `act1_ch06.png` | 180×140 |
| 動態圖層 | `assets/fx/<name>_<n>.png`（燭火、雪、落葉、劍光等逐格） | 依需要 |
| 對話立繪 | `assets/portraits/<char>_<expr>.png`；char = yan_gui_m / yan_gui_f / shen_hanzhou / pei_jiuniang / lei_zhenyue / bai_zhiqiu / ye_tan / lu_qingshan / wen_xiaolou / xiao_zhengyuan；expr = calm/smile/angry/sad/surprised/thinking（燕歸加 sulk/hurt，沈寒舟加 drunk/draw） | 64×96 |
| 角色小人（地圖與過招共用） | `assets/sprites/<id>.png` 一張 sprite sheet；id = disciple_m / disciple_f / shen_hanzhou / 其他 NPC 拼音 id / 敵人 id（data/enemies.json） | 每格 **32×32**（標準）；小型生物（如 poison_bug）可用 **16×16**；見下方「角色小人規格」 |
| UI 元件 | `assets/ui/*.png`（九宮格框、按鈕三態、數值條、圖示） | 圖示 12×12 |

每個資料夾附 `manifest.json`：列出檔案、尺寸、九宮格邊距（UI）、動畫幀率、錨點，供介面讀取。介面遇到缺檔時必須退回目前的程式繪製佔位圖，不可當掉。

## 角色小人規格（2026-12 修訂，依使用者指定）
RPG 像素小人採常見尺寸：**標準 32×32**，小型生物 16×16。地圖行走與過招畫面共用同一套小人，不另畫大尺寸過招角色。

每個角色一張 sprite sheet，格子大小固定（32 或 16），列＝動作與方向，欄＝影格：

| 列 | 內容 | 影格數 |
|---|---|---|
| 0–3 | 行走：下、左、右、上 | 4（站、跨左、站、跨右） |
| 4–7 | 攻擊：下、左、右、上 | 4（起勢、出招、收招、回位） |
| 8 | 受擊：下、左、右、上（各 1 格） | 4 |
| 9 | 待機呼吸（面向下）＋倒地 | 3 + 1 |

- 腳底對齊每格底邊往上 1 px；角色頭身比約 1:2（Q 版），32×32 內人形高約 28–30 px。
- 過招畫面以左右兩向的攻擊／受擊列演出，玩家面右、敵人面左。
- 每張 sheet 的 `manifest.json` 條目：`cell`（32 或 16）、`rows`（上表名稱）、`fps`（行走 6、攻擊 10）、`anchor`（腳底點）。

## 招式 Cut-in（企劃見 03_武學系統「招式 Cut-in 演出」）
| 素材 | 路徑 | 尺寸 | 負責 |
|---|---|---|---|
| 角色特寫（眼神＋兵器，面向右；對手版由介面水平翻轉） | `assets/cutin/<id>.png`，id 同 sprite（disciple_m / disciple_f / shen_hanzhou / bandit_chief…） | 120×48 | 角色 |
| 水墨帶（刷入 4 格） | `assets/ui/cutin_band_<n>.png` | 180×56 | 介面 |
| 速度線、墨點飛濺 | `assets/ui/cutin_speed_<n>.png`、`cutin_ink_<n>.png` | 180×56 | 介面 |
| 剛／柔／快、剋、圓滿 朱印 | `assets/ui/seal_<gang\|rou\|kuai\|ke\|yuanman>.png` | 16×16 | 介面 |
