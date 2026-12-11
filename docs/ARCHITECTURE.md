# 《江湖客棧記》程式架構與協作約定

企劃文件在 `docs/design/`（從企劃文件匯出，為唯一的設計依據）。本文件規定程式結構與各模組之間的介面，所有開發者（含子代理）都必須遵守。

## 工具鏈

- 引擎：Godot 4.4.1（`godot` 指令），只用 GDScript。
- 劇情腳本：Ink，以 `inklecate` 編譯成 JSON，執行期用 `addons/inkgd`（Godot 4 分支）。
- 測試：`godot --headless --path . -s res://tests/run_tests.gd`，可加 `-- 關鍵字` 只跑部分測試。
- 測試檔放在 `tests/`，檔名 `test_*.gd`，`extends "res://tests/test_case.gd"`，方法名 `test_*`。

## 目錄

| 目錄 | 內容 |
|---|---|
| `scripts/core/` | 純邏輯，`extends RefCounted`，不依賴 Node、場景或 UI，可在 headless 測試 |
| `scripts/ui/` | 場景腳本，只呼叫 core 的公開方法 |
| `data/` | 所有可調數值，JSON；鍵名用英文 snake_case，顯示文字用繁體中文 |
| `ink/` | `.ink` 原始檔；編譯產物放 `ink/build/*.json` |
| `scenes/` | `.tscn` |
| `tools/` | 模擬與平衡用的 headless 腳本 |
| `docs/dev/` | 各模組的開發筆記：實作時對企劃的假設、發現的企劃矛盾 |

## 程式原則

1. 數值一律來自 `data/*.json`，程式內不寫死企劃數字。
2. 隨機一律透過注入的 `RandomNumberGenerator`，測試時固定種子，確保可重現。
3. 企劃沒寫清楚的地方：選最簡單、可調的做法，並記在 `docs/dev/<模組>.md` 的「假設」段落，不要自行擴寫設計。
4. 發現企劃彼此矛盾：不要擅自決定，記在同檔案的「企劃矛盾」段落。

## 共用狀態鍵（所有模組必須使用這套名稱）

事件效果、條件、Ink 與存檔都用字串鍵指向遊戲狀態。

| 鍵 | 意義 | 範圍 |
|---|---|---|
| `attr.constitution` | 根骨 | 0–100 |
| `attr.inner_power` | 內力 | 0–100 |
| `attr.agility` | 身法 | 0–100 |
| `attr.insight` | 悟性 | 0–100 |
| `attr.courage` | 膽識 | 0–100 |
| `attr.charm` | 魅力 | 0–100 |
| `state.fatigue` / `state.mood` / `state.hp` | 疲勞／心境／氣血 | 0–100 |
| `res.silver` | 銀兩 | ≥ 0（客棧賒帳另計） |
| `bond.master` | 師徒情誼 | 0–100 |
| `favor.pei_jiuniang` `favor.bai_zhiqiu` `favor.lei_zhenyue` `favor.ye_tan` `favor.lu_qingshan` `favor.wen_xiaolou` | 裴九娘、白知秋、雷震岳、夜曇、陸青衫、溫小樓好感 | 0–100 |
| `align.chivalry` / `align.evil` | 俠義值／邪道值 | 各 0–100 |
| `trait.steadfast` `trait.carefree` `trait.calm` `trait.cunning` | 剛毅、灑脫、沉靜、狡黠點數 | ≥ 0 |
| `inn.level` / `inn.fame` / `inn.damage` | 客棧規模／名聲／受損 | 1–5／0–100／0–3 |
| `art.<武學id>.xp` | 武學熟練經驗 | ≥ 0 |
| `flag.<名稱>` | 劇情旗標 | bool 或 int |
| `time.month` | 第幾個月（第 n 章） | 1–36 |
| `time.week` | 當月第幾週 | 1–4 |

時間：一年依冬、春、夏、秋運行，每季 3 個月；`time.month` 1–3 為第一年冬季。季節 = `["winter","spring","summer","autumn"][((month-1) % 12) / 3]`，年份 = `(month-1) / 12 + 1`。

## 效果與條件的格式

事件、功課、闖蕩、Ink 都用同一種格式描述「改變什麼」與「需要什麼」，由 `GameState` 統一處理。

```json
{"effects": [
  {"op": "add", "key": "attr.charm", "value": 1},
  {"op": "set", "key": "flag.saw_broken_sword", "value": true}
]}
{"conditions": [
  {"key": "attr.agility", "gte": 30},
  {"key": "flag.joined_alliance", "eq": true}
]}
```

- `op`：`add`（加減，結果夾在範圍內）、`set`。
- 條件比較子：`gte`、`lte`、`eq`、`neq`；多個條件為 AND。
- `GameState` 公開：`get_value(key)`、`apply_effects(effects: Array)`、`check_conditions(conditions: Array) -> bool`、`to_dict()` / `from_dict()`（存檔）。

## 模組負責人

同時有多個開發者在同一目錄工作；只改自己負責的檔案，需要別人的介面時依本文件的約定實作或先寫替身，並在筆記中說明。

| 模組 | 負責檔案 |
|---|---|
| 養成與經營核心 | `scripts/core/game_state.gd`、`calendar.gd`、`schedule.gd`、`growth.gd`、`inn.gd`、`event_scheduler.gd`、`data/growth.json`、`data/inn.json`、`data/activities.json`、`tests/core/`、`tools/sim_growth.gd`、`docs/dev/core.md` |
| 武學與過招 | `scripts/core/martial_arts.gd`、`combat.gd`、`combat_ai.gd`、`data/martial_arts.json`、`data/enemies.json`、`tests/combat/`、`tools/sim_combat.gd`、`docs/dev/combat.md` |
| 劇情與闖蕩 | `scripts/core/story.gd`、`expedition.gd`、`ink_bridge.gd`、`data/map.json`、`data/events.json`、`ink/`、`tests/story/`、`docs/dev/story.md` |
| 介面 | `scenes/`、`scripts/ui/`、`assets/` |

不要執行 git 指令；版本由主控者提交。
