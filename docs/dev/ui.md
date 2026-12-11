# 介面與遊戲流程 開發筆記

負責檔案：`scenes/`、`scripts/ui/`、`scripts/game/`、`assets/ui/`、`assets/theme/`、`assets/fonts/`、`tools/art/ui_*.py`、`tests/ui/`、本檔。其他美術資料夾（`assets/bg`、`cg`、`fx`、`portraits`、`sprites`、`cutin`）由各自的美術負責，介面只依合約檔名讀取。core（`scripts/core/`）、`data/`、`ink/` 未修改；core 缺的東西以 `scripts/game/` 的薄轉接層處理，問題列在下方「core 介面問題」。

## 執行

| 目的 | 指令 |
|---|---|
| 玩遊戲 | `godot --path .`（視窗 540×960，原生 180×320 整數 3 倍） |
| 全部測試 | `godot --headless --path . -s res://tests/run_tests.gd`（212 個，含本模組 19 個） |
| 只跑本模組 | `godot --headless --path . -s res://tests/run_tests.gd -- tests/ui` |
| 透過真正介面自動玩 N 個月 | `godot --headless --path . -- --robot=7`（含工作執行緒的過招與闖蕩，印出摘要） |
| 截圖 | `xvfb-run -a godot --path . --rendering-driver opengl3 --rendering-method gl_compatibility -- --shots` → `docs/dev/screens/*.png`（540×960） |
| 快速預覽（不跑流程） | `xvfb-run -a godot --path . --rendering-driver opengl3 --rendering-method gl_compatibility -- --preview --out=<資料夾>` → `p_title`、`p_hub`、`p_hub_night`、`p_dialogue`、`p_duel`、`p_cutin`… |
| 產生介面美術 | `python3 tools/art/ui_frames.py && python3 tools/art/ui_icons.py && python3 tools/art/ui_cutin.py` → `assets/ui/*.png` ＋ `assets/ui/manifest.json`；檢查 `python3 tools/art/check_palette.py assets/ui` |
| 匯入新圖 | `godot --headless --path . --import`（加了 PNG 之後；沒匯入時 Art 會退回 `Image.load_from_file`） |
| 重新產生主題 | `godot --headless --path . -s res://scripts/ui/theme_builder.gd` → `assets/theme/main_theme.tres`（先產生介面美術） |

存檔：`user://save_slot1.json`（單一欄位；每週結束自動存，主畫面可手動存）。只在週與週之間存檔。

## 畫面流程

```
標題 ──新的江湖──> 序（開局問答，決定 opening_profile）──> 主畫面
     └─繼續（讀檔）────────────────────────────────────────> 主畫面

主畫面 ─排定本週─> 日程（4 時段＋即時試算）─開始這一週─>
    [週初事件：節慶、沒有 events.json 紀錄的主線章節]
    時段 1..4：結果文字框 → 若有事件：文字框（3 行一頁、點擊繼續、選項、名牌）
                                     └ Ink 的 # fight → 過招畫面 → 回到文字框
    週末（工作執行緒跑 schedule.end_week）
      └ 月底：客棧月結帳本 → 月底闖蕩（地圖選地點／同行者 → 路段卡片 ×3 → 過招畫面／事件 → 歸途）
      └ 季末：師門考校（性格定型結果、下一季教導方針與店規）
    → 自動存檔 → 主畫面
主畫面 ─客棧經營─> 規模／名聲／店規／住客／帳本／升級／夥計／設施（建、拆）
主畫面 ─徒弟狀態─> 資質、氣血疲勞心境、關係階段名稱、性格主傾向、武學與招式欄、研習秘笈
主畫面 ─江湖地圖─> 地點清單（開放狀態、星數、路費、季節狀況、事件數、攻克）
```

第 6 章「鏢隊過境」：`data/events.json` 的 `act1_ch06`（第 6 月第 1 週）由 core 的排程器在第一個時段結束時挑出，`game_session.begin_event()` 一律以 `story.start_chapter(月)` 播放；章中馬賊過招走互動過招畫面。

## 結構

| 檔案 | 內容 |
|---|---|
| `scripts/game/game_session.gd` | 持有 GameState、Calendar、Schedule、Growth、Inn、EventScheduler、Story（InkBridge）、Expedition、MartialArts／Combat。開局、存讀檔、週循環（`begin_week` / `run_slot` / `end_week`）、`preview_plan`、事件播放、過招（`create_duel` 互動、`auto_fight` 自動）、月底闖蕩（`auto_month_end`）、武學與招式欄。三個可替換 Callable：`fight_handler`、`event_handler`、`month_end_handler`（預設自動版，測試用） |
| `scripts/game/blocking_bridge.gd` | 把 core 的同步回呼接到非同步介面：同步呼叫放到工作執行緒（`run`），需要介面時 `ask()` 阻塞、主執行緒 `answer()` |
| `scripts/ui/main.gd` | 主控與流程；三層：`screen_root`、`overlay_root`（過招、闖蕩、帳本、考校）、`dialogue` |
| `scripts/ui/dialogue_box.gd` | 文字框：立繪（64×96）、角色色名牌、每畫面 3 行（ink_bridge 已切好）、閃爍 ▼ 游標、點擊繼續、選項（高亮框＋▶，上下鍵）、章節插圖（CG） |
| `scripts/ui/screens/*.gd` + `scenes/screens/*.tscn` | 標題、主畫面、日程、過招、地圖／闖蕩、客棧、狀態、考校；共用 `screen_base.gd`，以 `done` 訊號回報 |
| `scripts/ui/widgets/` | `stat_bar`（圖示＋9-slice 數值條）、`hub_scene`（客棧外景＋特效＋走動的徒弟）、`bg_view`（背景裁切＋特效）、`loc_view`（地點插圖）、`duel_view`（過招場景、精靈圖、震動、劍光）、`cutin_player`（招式特寫）、`sprite_sheet`（RPG 精靈表）、`bg_fx`（背景特效層與季節 LUT）、`inn_view`（缺圖時的客棧暫代圖） |
| `scripts/ui/art.gd` | 依合約檔名載入美術：`tex`、`frames`、`ui`、`icon`、`portrait`、`nameplate`、`sheet`、`cutin`；讀不到回傳 null（呼叫端各自退回） |
| `scripts/ui/cutin_rules.gd` | 招式 cut-in 觸發判定（純函式，測試直接呼叫） |
| `scripts/ui/settings.gd` | 介面設定 `user://settings.cfg`（`[duel] cutin`） |
| `scripts/ui/ui_kit.gd` | 元件工廠、顯示名稱、`C(色名)` 讀調色盤 |
| `scripts/ui/theme_builder.gd` → `assets/theme/main_theme.tres` | 唯一的主題：48 色調色盤（型別 `Palette`：`ink0`…`dusk*` 全部 48 色，另有舊名別名 ink、night、stone、paper、sand、vermilion、azure、gamboge）、字型、StyleBoxTexture 9-slice（`assets/ui/manifest.json` 的 margin／content；花紋邊一律 TILE 不拉伸；缺圖退回 StyleBoxFlat）。變體：`ButtonMain`（朱印）、`ButtonWood`、`ButtonCard`、`ButtonChoice`、`PanelDark`、`PanelSand`、`PanelWood`、`PanelDialogue`、`PanelSel`、`LabelLight`、`LabelMuted`、`LabelAccent`、`LabelGold`、`LabelTitle`／`LabelHeader`（16 px）… |
| `scripts/ui/screenshot_driver.gd` | `--shots` 截圖與 `--robot` 自動操作 |
| `assets/fonts/` | Cubic 11（俐方體11號）＋ `OFL.txt` ＋原始 README；Unifont 16 px 子集＋ `Unifont_OFL.txt` |

執行緒安全：工作執行緒在 `ask()` 等待時只有主執行緒動 GameState；主執行緒在 `run()` 期間只 `await`。Ink（inkgd 需要場景樹節點）一律在主執行緒執行。

## 字型

Cubic 11（俐方體11號）v1.451，取自 `raw.githubusercontent.com/ACh-K/Cubic-11/main/fonts/ttf/Cubic_11.ttf`（GitHub API 與 Releases 頁面在此環境被擋，raw 可用）。`OFL.txt` 確認為 **SIL Open Font License 1.1**（基於 M+ BITMAP FONTS / M+ gothic 12r，皆可商用）；README 註明「Cubic」「俐方體」為保留名稱（未修改字型，可沿用原名）、不得單獨販售字型、發行時須附 OFL.txt。匯入設定：關閉反鋸齒、hinting、次像素定位；正文 12 px。

標題 16 px：GNU Unifont 15.0.01（npm `@fontpkg/unifont`），雙授權，本專案依 **SIL OFL 1.1** 使用，未宣告保留字型名稱。以 pyftsubset 取子集（CJK 統一表意文字、全形、標點等，未改字形）→ `Unifont_16_subset.ttf`，授權與修改說明見 `Unifont_OFL.txt`。只用於 `LabelTitle`／`LabelHeader`、招式特寫的招式名。

字型缺字（目前以系統字型代替）：`攥`（enemies.json）、`趔`、`趄`（martial_arts.json）、`啐`（ink 第 6 章）。UI 本身已避開缺字符號（✓ ▶ ✕ 改為 ● ×）。

## 美術（介面 48 色重繪）

所有介面圖由 `tools/art/ui_*.py` 以 `assets/palette/main48.json` 產生（ASCII 範本＋自動 sel-out 外框，光源左上），輸出 `assets/ui/`：
- 外框（9-slice，常態／hover／按下／停用）：宣紙面板（墨暈邊＋角飾）、舊紙、墨色、木框（客棧畫面，銅角）、對話框（雲紋角＋朱點）；按鈕一般／朱印主按鈕／木牌／卡片；選項高亮框（藤黃底＋朱色角括）與 ▶ 標記。
- 數值條：`bar_frame` ＋ 雙色調帶高光的 `bar_fill_{red,blue,gold,grey,green,teal}`（2 px 寬，TILE）。
- 名牌：`nameplate_<角色>`，用各角色代表色；文字色寫在 manifest（`text`）。
- 12×12 圖示：6 資質、銀兩、疲勞、心境、四季、11 種活動。
- 游標：`cursor_0/1`（閃爍並上下跳 1 px 的 ▼）。
- Cut-in：`cutin_band_0..3`（180×56 水墨帶刷入）、`cutin_speed_*`、`cutin_ink_*`、16×16 `seal_{gang,rou,kuai,ke,yuanman}`、`dim_checker`（2×2 棋盤，取代半透明壓暗）。
- `bg_paper`（宣紙紋 32×32 平鋪）、`sep_brush`、捲軸。

像素規則：原生 180×320、整數倍、最近鄰；所有圖都以 1× 原生大小繪製，不縮放（裁切代替縮放）。不用半透明疊色（壓暗用棋盤抖色、受擊閃白用剪影、季節用調色盤 LUT），畫面上不出現色盤外的顏色。

## 美術整合（合約檔名）與缺檔退回

`scripts/ui/art.gd` 先讀匯入資源（`res://`），沒有就 `Image.load_from_file`；讀不到回傳 null。每個畫面在有圖／沒圖兩種情況都能建立（`tests/ui/test_art.gd`）。

| 位置 | 讀取 | 沒有圖時 |
|---|---|---|
| 標題 | `bg/title.png`（＋ `snow_*` 特效）、直式金字匾額 | 文字標題＋冬夜客棧外景（或暫代圖） |
| 主畫面 | `bg/inn_exterior_<season>_<day\|night>.png`，manifest 的 `fx`（`snow_far/near`、`leaves`、`lantern@錨點`）；夜景窗光以調色盤循環 shader 閃動；徒弟用 `sprites/disciple_m.png` 走路列在 `anchors.guest_area` 內走動、停下、待機 | `inn_view` 暫代圖；缺特效 manifest 時依季節退回雪／落葉 |
| 文字框 | `portraits/<char>_<expr>.png`（64×96，缺表情退回 `calm`）、`nameplate_<char>`；說話者 id 對應：`disciple`→`yan_gui_m`、`master`→`shen_hanzhou` | 無立繪則名牌靠左、文字框滿寬；無名牌圖用 `PanelDark` |
| 章節插圖 | `cg/<chapter knot>.png`（目前 `act1_ch06`，章節開始時顯示，180×140，下方墨色底）；過招後恢復 | 不顯示 |
| 過招 | `bg/duel_<terrain>.png`（地點 terrain，客棧內為 `duel_inn`），非客棧依季節套 `bg/manifest.json` 的 `luts.<season>_day`；`sprites/<id>.png`：玩家朝右、對手朝左，待機、攻擊列（突進）、受擊列＋剪影閃白、倒地；頭上名字＋氣血條；受擊震動；克制時閃光＋「剋」印＋劍光（`fx/slash_*`，對手版翻轉；無圖則程式繪製弧光）；決勝定格 0.5 秒 | 地形色塊背景、暫代人形 |
| 地圖／闖蕩 | `bg/loc_<id>.png` 裁中央；路段畫面徒弟沿走路列走動 | 不顯示插圖 |
| 客棧經營／帳本 | `bg/inn_interior_<day\|night>.png` 裁 176×96 | 不顯示 |
| 招式特寫 | `cutin/<id>.png`（120×48，對手版水平翻轉） | 只有水墨帶＋招式名 |

精靈表（`assets/sprites/manifest.json`）：格子 32×32（小動物 16×16，缺欄位時以圖高 / 10 推算），列 0–3 走路下左右上、4–7 攻擊、8 受擊、9 待機＋倒地；fps 與腳底錨點取自 manifest（預設 cell/2, cell−1）。

## 日夜規則（主畫面）

`hub.gd` 的 `is_night(week, playing)`：每月第 1–3 週白天、第 4 週（月底）夜景；排完日程、本週進行中（時段結果、事件、週末結算）一律夜景，表示「一天結束」。客棧內景：月底帳本與第 4 週用夜景。過招背景只用白天版加季節 LUT（客棧內不套）。

## 招式 Cut-in

`cutin_rules.gd` 由每回合的戰鬥結果推導（不改 core）：
- 完整（約 1.0 秒）：玩家出變招（招式 `variant`）；頭目出絕招（`signature`，資料沒有時以頭目威力最高的招代替）；頭目過半換招（`boss_shifted` 由 false 變 true）。
- 圓滿（約 1.2 秒，加圓滿印）：武學 tier 達圓滿後的首次實戰，每份存檔每門一次（`game_session.cutin_yuanman_seen` 進存檔）。
- 短演出（一律播）：克制成功閃光＋剋印約 0.4 秒；決勝一擊或點到為止定格＋劍光殘影約 0.5 秒。
- 演出：壓暗 → 水墨帶斜向刷入 → 特寫滑入 → 16 px 招式名＋類別印 → 停留 → 刷出；點擊或確認鍵跳過。
- 設定：標題畫面「招式特寫」按鈕循環 每場首次（預設）／全部／關閉，存在 `user://settings.cfg` 的 `[duel] cutin`，與存檔分開；只影響完整 cut-in。

## 美術 API 缺口

1. **表情**：ink_bridge 的 screen 步驟沒有表情欄位；介面讀 `step.expression` 或 `expr:<名>` 標籤（有就用），否則一律 `calm`。
2. **絕招**：招式資料沒有 `signature` 欄位，暫以頭目威力最高的招代替。
3. **頭目換招**：只能從 `Combat.boss_shifted` 的變化推測，沒有事件或回傳欄位。
4. **性別**：沒有命名與性別選擇，固定用 `disciple_m`／`yan_gui_m`（`_f` 已就緒）。
5. **說話者 id**：Ink 的 `disciple`、`master` 與美術的角色 id 不同，介面以對照表轉換；未來的新說話者要加進 `Art.SPEAKER_CHAR`。
6. 每行字數問題（core 介面問題 7）仍在；文字框依 6 行設計。

## 假設

1. **闖蕩時機**：照 core 的「月結 → 闖蕩 → 考校」順序，闖蕩畫面在 `calendar.month_ended`（Schedule 的月結之後連線）裡執行；因為該訊號在 `schedule.end_week()` 內同步發出，`end_week()` 放在工作執行緒跑（見 core 介面問題 1）。
2. **氣血回復**：core 與企劃都沒有每週回復的規則。暫定每週開始 +20，藥房 ×2（`game_session.gd` 頂端常數）。
3. **已學武學**：`basic_fist` ＋ 所有 `flag.learned_<id>` 為真的武學（與 `data/map.json` 的條件一致）。取得秘笈（`flag.manual_<id>`）且符合 `can_learn` 時，狀態畫面出現「研習秘笈」。
4. **招式欄**：還沒有編輯介面，自動配置：剛、柔、快各取可用招式中威力最高者，再依威力補滿 4 格；未解鎖的基礎拳腳變招留在欄位裡（`make_player_fighter` 會自動略過）。招式欄與心法／輕功存在 session 存檔，不在 GameState。
5. **劇情旗標的轉接**：`flag.cancel_slots_next_week`（取消 n 個時段）與 `flag.runaway_weeks`（離家期間整週取消）在週初改成休息並清除／遞減。
6. **NPC 好感的階段名稱**：企劃只說「以階段名稱顯示」沒給名稱，暫用師徒情誼的階段名（陌生、親近、信任、託付、如親）。
7. **隱藏數值**：效果提示只顯示資質、疲勞、心境、氣血、銀兩、名聲；情誼、好感、正邪、性格點數不顯示數字。
8. **開局問答**：一題四選項，選項文字是介面自擬（對應 `opening_profiles` 的 default、nimble、warm、bold）；徒弟名固定「燕歸」、代名詞「他」（尚無命名與性別畫面）。
9. **主線任務月份**（第 9、18–19、31–35 月）：章節內容尚未撰寫，月底只顯示一句說明、不闖蕩。
10. **闖蕩路段卡片**：顯示路段類型名稱與路標提示（企劃「路標上的圖示透露類型」，圖示待美術）。
11. **自動模式**（測試、`--robot` 快轉）：選項一律選第一個；過招用 combat_ai 的 `faction` 策略；闖蕩選開放、付得起、星數最低的地點，每段走第一條路，氣血 < 35 時回程或不出門。
12. **地圖排列**：依圈數由遠到近，捲到最底（近郊）開啟，對應「風沙渡在最下方」。
13. **存檔**：單一欄位，週中不存（時段之間的排程狀態不在 GameState）。

## core 介面問題

1. **同步回呼無法接互動介面**：`expedition.gd` 的 `resolve_fight` / `run_event` 必須立刻回傳結果；`calendar.month_ended` 在 `schedule.end_week()` 內同步發出，闖蕩只能在其中進行。目前以工作執行緒＋號誌（`blocking_bridge.gd`）繞過。建議 core 提供像 InkBridge 一樣的逐步介面：`choose_path()` 遇到過招時回傳 `{type: "fight", enemy_id, context}`、`submit_fight_result()` 後繼續；`end_week()` 拆成「週末簿記」與 `finish_month()`。
2. **月結報告取不到**：`month_ended` 處理期間，月結結果只在私有的 `schedule._month_report`（`end_week()` 回傳後才公開）。轉接層直接讀私有變數；建議訊號帶出報告或提供 getter。
3. **沒有「已學會的武學」與招式欄狀態**：GameState 只有 `art.<id>.xp`，martial_arts 要求遊戲層提供 loadout；地圖資料又讀 `flag.learned_<id>`。轉接層以旗標＋session 存檔處理，建議由 core 持有並進存檔。
4. **氣血不會回復**：過招以 `state.hp` set 回寫、闖蕩休整 +20，除此之外沒有任何回復規則（企劃也沒有數字）。見假設 2。
5. **沒有讀者的劇情旗標**：`flag.lu_qingshan_visit_pending`、`flag.runaway_jianghu_event`、`flag.evil_guest_banned_until_month`、`flag.ye_tan_bond2_after_month` 沒有任何模組讀取；`flag.cancel_slots_next_week`、`flag.runaway_weeks` 由轉接層處理（假設 5），應移進 core。
6. **兩套「已發生」紀錄**：排程器用 `state.events.seen`，Story 用 `flag.seen_<id>`；在 events.json 沒有紀錄的主線章節不會被排程器挑出。轉接層：`once` 事件以 `flag.seen_` 為準；有 knot 但沒有紀錄的章節在當月第 1 週開頭播放。
7. **每行字數與畫面寬度矛盾**：`ink_bridge.gd` 以每行 20 字切畫面（00 開發計畫「3 行約 60 字」），但 180 px 寬、12 px 正文字型（同一份企劃）一行最多約 14 字。實際上一個「3 行」畫面會顯示成 4–6 行；文字框高度依 6 行設計。需要企劃決定：每行 14 字（`chars_per_line = 14`），或改用更小的字型。
8. **過招 view 沒有對手內力**：`begin_round()` 的 view 只有雙方氣血與自己的內力，對手內力由 `combat.fighter("b")` 讀取。
9. **闖蕩本趟所得**：只有私有 `_silver_gained`；介面自行加總路段效果。歸途評語 knot（`exp_comment_*`）尚未撰寫，介面用固定文字。
10. **開局設定名稱**：`opening_profiles.default.name` 是開發用說明（「預設（根骨偏低、悟性偏高）」），不能直接當選項文字。
11. **小問題**：地圖探索給的 `flag.item_herb` 經 GameState 加總後變成浮點數（1.0）；`--robot` 結束時有 ObjectDB 洩漏警告（協程中途結束，無害）。

## 尚未製作

招式欄編輯、命名與性別、結局判定與圖鑑、存檔欄位選擇與「季末前回溯」、書肆／黑市購買、同行者對話、BGM 與音效。尚未交付的美術（缺檔時自動退回）：夜曇、白芷秋、陸青衫、溫小樓、蕭正元的立繪，多數敵人精靈圖（目前有 bandit_chief、horse_bandit、thug、drunkard、sand_wolf），act1_ch06 以外的 CG，其他角色的 cut-in 特寫。

## 截圖

`docs/dev/screens/`：01 標題、02 開局問答、03 主畫面、04 日程、05 選功課、06 文字框（名牌）、07 時段結果、08 選項、09 過招（模糊起勢）、10 過招結算、11 過招結束、12 月結帳本、13 月底闖蕩地圖、14 路段選擇、15 師門考校、16 客棧經營、17 徒弟狀態、18 江湖地圖、19 招式特寫（玩家變招）、20 招式特寫（頭目絕招，對手版翻轉）、21 主畫面夜景（燈籠、窗光）。
