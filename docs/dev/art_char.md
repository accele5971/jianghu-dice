# 人物美術（立繪、小人、cut-in）

這份文件說明人物素材的產生方式、圖層系統、怎麼重跑，以及完成與待辦的項目。共通規則見 `art_contract.md`：只用主調色盤 48 色、左上光源、選擇性描邊、可重跑。

總覽圖（2 倍）：`docs/dev/art_char_sheet.png`

## 重跑

```
python3 tools/art/char_portraits.py [角色 ...]     # assets/portraits/*.png + manifest.json
python3 tools/art/char_sprites.py   [id ...]       # assets/sprites/<id>.png + manifest.json
python3 tools/art/char_cutins.py    [id ...]       # assets/cutin/<id>.png + manifest.json
python3 tools/art/char_sheet.py                    # docs/dev/art_char_sheet.png
python3 tools/art/check_palette.py assets/portraits assets/sprites assets/cutin
```

- 每個腳本都可以加 `--preview <資料夾>`，輸出 4 倍放大的檢查圖。
- 腳本不使用亂數（cut-in 的乾筆紋路用固定公式），所以重跑的結果每次都相同。

## 共用函式庫 `tools/art/char_lib.py`

**材質（material）**
- 每種材質是一條 6 階色階（0 最暗、5 最亮），顏色全部取自主調色盤，例如 `skin`、`hair_kb`（帶石青光澤的黑髮）、`azure_d`（沈寒舟的舊袍）、`hemp_d`（粗布）、`gamb`（藤黃）。
- 畫布上每個像素存的是「材質 + 明度階 + 部件 id」，不是 RGB。所以換色只要換材質，加深或提亮也只是調整明度階。
- 有些材質的陰影跨用別的色階，用來做色相偏移。例如 `ochre` 的陰影走木色，`hemp` 的最暗階走木色。

**著色 `Canvas.shade(mask, material, …)`**
- 先用遮罩的距離場算出一個圓頂高度，求出法線後，跟左上偏前方的光源做 Lambert 計算，再量化成 5 階。
- 因為光源固定在左上，亮面一定在左上、暗面在右下，不會出現四周一圈暗、中間亮的枕頭式陰影。

**選擇性描邊 `Canvas.selout()`**
- 描在剪影內側一圈。
- 外側朝右或朝下的邊（背光側）用墨色 k0。
- 朝左或朝上的邊（受光側）用本地色加深 2 階。
- 立繪與 cut-in 的裁切邊（底邊，以及 cut-in 的左邊）不描。

**其他輔助函式**
- `cast`：投影，例如頭髮投在額頭、下巴投在脖子。
- `seam`：部件交界的內描邊。
- `sheen`：髮絲光澤環，一束一束斷開。
- `stamp`：ASCII 手繪貼圖。

**`Figure`**
- 小人專用，只記錄「完整遮罩 + 材質」，延後著色。
- 鏡像（右向 = 左向的鏡像）或旋轉（倒地）都在著色之前做，所以轉過的圖光源仍然在左上。

## 立繪（64×96，`char_portraits.py`）

**圖層順序（由後到前）**
1. 後髮或髮辮
2. 身體：手臂 → 軀幹 → 中衣 → 交領（右衽，y 字形）→ 補丁、衣褶 → 腰帶、配件
3. 頸
4. 耳
5. 臉
6. 前髮（一綹一綹分別著色，做出髮束）
7. 五官（表情層）
8. 表情附加物（淚、紅暈、包紮、擦傷）
9. 描邊

**頭部底稿與表情**
- `HEADS` 有三種頭部底稿：`child`（燕歸）、`man`、`woman`，都是朝畫面右側的 3/4 側臉，ASCII 繪製。
- 表情只換五官層。`CHILD_FACES`、`MAN_FACES`、`WOMAN_FACES` 每種表情由兩張 ASCII 組成：一張眼眉（近眼大、遠眼窄；墨色眼線、眼白、虹膜兩階、左上高光），一張鼻嘴。

**換裝與換色**
- 換裝就是換身體層的多邊形和材質。`adult_body()` 是成人身體的共用骨架，`vest()`、`gourd()`、`braid()` 是可重複使用的配件。
- 燕歸的膚色和髮色由 `yan_gui(gender, expr, skin=, hair=)` 的參數切換，可用 `skin` / `skin_mid` / `skin_tan` 與 `hair_kb` / `hair_k` / `hair_w`。
- 第二年和出師的服裝，只要在 `yan_gui` 加分支，替換身體層即可。

**角色設計**
- **燕歸・男**：粗布短打、補丁、藤黃腰帶、草繩束髻、頸掛半塊雁形玉珮。
- **燕歸・女**：同一套衣服，改成兩條麻花辮，辮尾用草繩紮。
- **沈寒舟（掌櫃便服）**：深石青舊袍、羊皮坎肩（毛邊）、酒葫蘆、灰白鬢角、短鬚、木簪髮髻。
  - `drunk`：半閉眼加紅暈。
  - `draw`：左手持劍直立，眼神轉厲。
- **裴九娘**：赭紅短衣、粗麻圍裙（焦痕）、捲袖露出前臂、暗紅頭巾包髻。
- **雷震岳**：褐袍、鐵護肩、斜跨皮帶（銅釘）、鐵護腕、虯髯、皮頭帶。

## 小人（32×32 sprite sheet，`char_sprites.py`）

**格式**：依 `art_contract.md`「角色小人規格」，4 欄 × 10 列：
- 列 0–3：行走（下、左、右、上）
- 列 4–7：攻擊（起勢、出招、收招、回位）
- 列 8：受擊（下、左、右、上）
- 列 9：待機呼吸 ×3（第 3 格眨眼）＋倒地

**比例與錨點**
- Q 版約 2 頭身：頭 16×15，身體約 15 px，人形總高 30 px。
- 腳底在 y=30，錨點 `[16, 30]`。

**做法**
- 頭部：底稿臉（`FACE`，分正、側、背三向）疊上各角色的髮型 ASCII（`HAIR_*`）。
- 身體、四肢、兵器：用參數姿勢繪製（`make_pose` / `attack_pose`）。
- 右向列是左向列鏡像後重新打光的結果。
- 倒地格：把側面圖順時針轉 90° 後再著色。
- 劍光弧：出招格加一道白、淺石青兩色的弧線。

**角色**
- **disciple_m / disciple_f（徒弟兩性各一套）**：入門版，赤手空拳（沖拳），差別在髮型：男生頭頂草繩髻，女生雙辮。之後換裝只需要換 spec 裡的 `top` / `pants` / `weapon` 等材質。
- **shen_hanzhou**：長袍、坎肩、葫蘆，用劍。
- **horse_bandit**：包頭布、紅面巾、皮背心、綁腿，持單刀。
- **drunkard**：敞襟大肚、紅鼻、手提酒罈，空手。
- **thug**：竹青頭巾、無袖黑褂、壯臂，空手。
- **bandit_chief**：光頭有疤、黑羽披肩、鐵護腕，持雙刀。
- **sand_wolf**：四足，32 格；正面、側面、背面各自繪製；出招是撲咬，有張口與爪光。
- **pei_jiuniang / lei_zhenyue（地圖 NPC）**：只有行走與待機。manifest 裡這兩張的 `rows` 在攻擊與受擊列標為 `null`。

**manifest**：`assets/sprites/manifest.json`，每張 sheet 有 `cell`、`columns`、`rows`、`frames`、`fps`（行走 6、攻擊 10、待機 3）、`anchor`。

## Cut-in（120×48，`char_cutins.py`）

- 構圖：3/4 側臉的眼神特寫，上下裁切，加上右側斜切入畫的兵器與速度線，透明底，面向右。
- 眼睛是大尺寸 ASCII，分兩組：年輕（圓）和凌厲（上眼瞼壓低）。虹膜的亮階用角色代表色：燕歸藤黃、沈寒舟石青、寨主藤黃獸瞳。
- 鼻樑、鼻下影、遠側臉頰降一階（交界處用抖色）。
- 頭髮用乾筆斜紋提亮，模擬飛白。

**已完成的 cut-in**
- `disciple_m` / `disciple_f`：握拳，藤黃纏腕。
- `shen_hanzhou`：灰白鬢角、劍。
- `bandit_chief`：光頭、刀疤、黑羽、雙刀交叉。

## 完成與待辦

### 已完成
- 立繪：
  - yan_gui_m、yan_gui_f：8 種表情。
  - shen_hanzhou：掌櫃便服 8 種表情。
  - pei_jiuniang、lei_zhenyue：各 6 種表情。
- 小人：
  - 完整 10 列：disciple_m、disciple_f、shen_hanzhou、horse_bandit、drunkard、thug、bandit_chief、sand_wolf。
  - 只有行走與待機：pei_jiuniang、lei_zhenyue。
- Cut-in：disciple_m、disciple_f、shen_hanzhou、bandit_chief。

### 待辦
- 立繪：
  - bai_zhiqiu、ye_tan（聖女裝、便服）、lu_qingshan、wen_xiaolou（書生、天機閣）、xiao_zhengyuan（正裝、真面目）、方鶴。
  - 沈寒舟「重新拔劍」版。
  - 燕歸第二年 4 套與出師 13 套服裝（每種性別各一）。
  - 燕歸另外 2 種髮型與膚色的組合（參數已支援，尚未輸出）。
- 小人：
  - 其餘敵人：water_bandit、tomb_raider、mystery_swordsman、black_market_thug、mountain_bandit、masked_man、frontier_raider、alliance_patrol、poison_bug（16×16）、alliance_disciple、chiyan_disciple、iron_guard（喬裝版與鐵甲版）、mech_puppet、treasure_hunter。
  - 其他 NPC 小人。
  - 徒弟各職業的攻擊變體（目前全部是沖拳）。
- Cut-in：其餘頭目與燕歸各成長階段。
- 品質：
  - 沙狼的正面與背面還偏簡略。
  - 成人立繪的手只在 `draw` 出現。
