# 介面與遊戲流程 開發筆記

負責檔案：`scenes/`、`scripts/ui/`、`scripts/game/`、`assets/`、`tests/ui/`、本檔。core（`scripts/core/`）、`data/`、`ink/` 未修改；core 缺的東西以 `scripts/game/` 的薄轉接層處理，問題列在下方「core 介面問題」。

## 執行

| 目的 | 指令 |
|---|---|
| 玩遊戲 | `godot --path .`（視窗 540×960，原生 180×320 整數 3 倍） |
| 全部測試 | `godot --headless --path . -s res://tests/run_tests.gd`（205 個，含本模組 12 個） |
| 只跑本模組 | `godot --headless --path . -s res://tests/run_tests.gd -- tests/ui` |
| 透過真正介面自動玩 N 個月 | `godot --headless --path . -- --robot=7`（含工作執行緒的過招與闖蕩，印出摘要） |
| 截圖 | `xvfb-run -a godot --path . --rendering-driver opengl3 --rendering-method gl_compatibility -- --shots` → `docs/dev/screens/*.png`（540×960） |
| 重新產生主題 | `godot --headless --path . -s res://scripts/ui/theme_builder.gd` → `assets/theme/main_theme.tres` |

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
| `scripts/ui/dialogue_box.gd` | 文字框：名牌、每畫面 3 行（ink_bridge 已切好）、點擊繼續、選項 |
| `scripts/ui/screens/*.gd` + `scenes/screens/*.tscn` | 標題、主畫面、日程、過招、地圖／闖蕩、客棧、狀態、考校；共用 `screen_base.gd`，以 `done` 訊號回報 |
| `scripts/ui/widgets/` | `stat_bar`（數值條）、`inn_view`（客棧外觀暫代圖）、`duel_view`（過招暫代圖） |
| `scripts/ui/ui_kit.gd` | 元件工廠、顯示名稱、`C(色名)` 讀調色盤 |
| `scripts/ui/theme_builder.gd` → `assets/theme/main_theme.tres` | 唯一的主題：8 色調色盤（型別 `Palette`：ink、night、stone、paper、sand、vermilion、azure、gamboge）、字型、按鈕／面板樣式與變體（`ButtonMain`、`ButtonCard`、`PanelDark`、`PanelSand`、`LabelMuted`、`LabelAccent`、`LabelTitle`…） |
| `scripts/ui/screenshot_driver.gd` | `--shots` 截圖與 `--robot` 自動操作 |
| `assets/fonts/` | Cubic 11（俐方體11號）＋ `OFL.txt` ＋原始 README |

執行緒安全：工作執行緒在 `ask()` 等待時只有主執行緒動 GameState；主執行緒在 `run()` 期間只 `await`。Ink（inkgd 需要場景樹節點）一律在主執行緒執行。

## 字型

Cubic 11（俐方體11號）v1.451，取自 `raw.githubusercontent.com/ACh-K/Cubic-11/main/fonts/ttf/Cubic_11.ttf`（GitHub API 與 Releases 頁面在此環境被擋，raw 可用）。`OFL.txt` 確認為 **SIL Open Font License 1.1**（基於 M+ BITMAP FONTS / M+ gothic 12r，皆可商用）；README 註明「Cubic」「俐方體」為保留名稱（未修改字型，可沿用原名）、不得單獨販售字型、發行時須附 OFL.txt。匯入設定：關閉反鋸齒、hinting、次像素定位；正文 12 px、標題 24 px（整數倍）。

字型缺字（目前以系統字型代替）：`攥`（enemies.json）、`趔`、`趄`（martial_arts.json）、`啐`（ink 第 6 章）。UI 本身已避開缺字符號（✓ ▶ ✕ 改為 ● ×）。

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

招式欄編輯、命名與性別、結局判定與圖鑑、存檔欄位選擇與「季末前回溯」、書肆／黑市購買、同行者對話、BGM 與音效、正式像素美術（目前全部是 8 色平塗暫代圖）。

## 截圖

`docs/dev/screens/`：01 標題、02 開局問答、03 主畫面、04 日程、05 選功課、06 文字框（名牌）、07 時段結果、08 選項、09 過招（模糊起勢）、10 過招結算、11 過招結束、12 月結帳本、13 月底闖蕩地圖、14 路段選擇、15 師門考校、16 客棧經營、17 徒弟狀態、18 江湖地圖。
