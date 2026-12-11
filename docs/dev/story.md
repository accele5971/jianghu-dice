# 劇情與闖蕩模組 開發筆記

負責檔案：`scripts/core/story.gd`、`expedition.gd`、`ink_bridge.gd`、`data/map.json`、`data/events.json`、`ink/`、`tests/story/`、本檔。

## inkgd 在 Godot 4.4.1 headless 的驗證結果

可以用，**不需修改 `addons/inkgd`**。已驗證：載入 inklecate 編譯的 JSON（inkVersion 21）、`continue_story()`、`current_tags`（含 tag-only 行、選項標籤、`{運算式}` 動態標籤）、`current_choices` / `choose_choice_index()`、`variables_state.get_variable()` / `set_variable()`、在兩次 `continue_story()` 之間改變數（過招結果）會被下一行讀到、`CNT?` 拜訪次數。

注意事項（已在 `ink_bridge.gd` 處理）：

- 變數存取要用 `get_variable` / `set_variable`；`variables_state.get()/set()` 會撞上 Godot 4 `Object` 的同名原生方法，靜默失敗。
- inkgd 需要場景樹根節點下有 `__InkRuntime` 節點。`InkRuntimeManager.init()` 會先 `get_node()` 而印出一行假的「Node not found」錯誤，所以改由 `InkBridge.ensure_runtime()` 直接建立節點並把它傳給 `InkStory.new(json, runtime)`。
- runtime 預設 `stop_execution_on_error = true` 會在 debug 版用 `assert` 停住；橋接把它設為 false，錯誤收進 `bridge.errors`。
- 遊戲中請在主場景就緒後呼叫一次 `InkBridge.ensure_runtime()`（不要在子節點 `_ready` 裡、根節點仍在建立子節點時呼叫，否則 `add_child` 會失敗）。headless 測試在 `SceneTree._initialize` 中可直接使用。

編譯：`sh ink/build.sh`（= `inklecate -o ink/build/main.json ink/main.ink`）。所有 `.ink` 由 `ink/main.ink` 以 `INCLUDE` 收進同一份故事。

## 公開 API

**`ink_bridge.gd`**（UI 無關的逐步 API）

| 方法 | 說明 |
|---|---|
| `load_story_file(path)` / `load_story_json(text)` | 載入編譯後的故事 |
| `attach_state(state)` | GameState 或替身（`get_value` / `apply_effects` / `check_conditions`） |
| `start(knot, extra_vars := {})` | 重設 Ink 狀態 → 同步遊戲狀態到 `xxx__yyy` 變數 → 設 extra_vars → 從 knot 開始 |
| `next_step() -> Dictionary` | `screen`（`lines`、`speaker`、`effects`）、`choices`（`index`、`text`、`tags`）、`fight`（`enemy_id`、`context`）、`end`（`effects`） |
| `choose(index)` / `submit_fight_result({won, effects})` | 回應選項／過招 |
| `run_auto(choice_picker, fight_resolver)` | 無介面一次跑完（測試、模擬） |
| 靜態：`parse_fx_tag`、`parse_tags`、`key_to_var`、`var_to_key`、`split_screens`、`split_long_text`、`display_lines` | 可單獨測試的工具 |

**`story.gd`**：`Story.new(state)` 讀 `data/events.json` 與 `ink/build/main.json`。`get_event(id)`、`list_events(category, activity)`、`is_event_available(id)`、`chapter_knot(month)`、`start_event(id)`、`start_chapter(month)`、`next_step()`、`choose()`、`submit_fight_result()`、`run_event_auto(id, picker)`；屬性 `resolve_fight: Callable` 設定後自動結算過招。事件跑完時寫入 `flag.seen_<id>`。

**`expedition.gd`**：`Expedition.new(map, state, rng, resolve_fight, run_event := Callable())`，`Expedition.load_map()`。
查詢：`list_locations()`、`is_unlocked(loc)`、`effective_risk(loc)`、`travel_cost(loc)`、`story_override(month)`、`available_companions()`、`can_start(id, companion) -> {ok, reason}`、`encounter_chance(type)`、`eligible_encounters()`、`explore_score()`。
進行：`start(id, companion)`、`get_options()`、`choose_path(i) -> 路段紀錄`、`can_return()`、`return_home()`、`is_finished()`、`get_summary()`。可選屬性 `event_records`（江湖事件紀錄，條件不成立的槽位不抽）。

- `resolve_fight(enemy_id, context) -> {won, effects, assist_used?}`：context 含 `location_id`、`risk`、`recommended_attr`、`season`、`segment`、`is_boss`、`extra`、`assist`（`{companion, style, ...}`，空字典表示無支援）。**效果由闖蕩模組套用**，過招模組只回傳。
- `run_event(event_id, context) -> {completed, effects, pending?}`：呼叫端以 InkBridge 執行並**自行套用**效果；回傳的 effects 只用來記帳（例如本次所得銀兩）。

## Ink 撰寫規範

**檔案與 knot 命名**

- 主線：`ink/act<幕>/act<幕>_ch<兩位數章>.ink`，knot `act1_ch06`（`Story.chapter_knot(month)`）。章內分段用 stitch（`= duel`）。
- 事件：`ink/events/<event_id>.ink`，knot 名稱 = `data/events.json` 的 `ink_knot`（預設與 id 相同），前綴依類別：`daily_`、`bond_<人物>_<段>`、`crisis_`、`festival_`、`jh_`（江湖）、`enc_`（奇遇）。
- 新檔要加進 `ink/main.ink` 的 `INCLUDE`，並重新編譯。

**變數**

- 遊戲狀態鍵的 `.` 換成 `__`：`attr.agility` → `attr__agility`、`favor.lei_zhenyue` → `favor__lei_zhenyue`、`inn.facility.stable` → `inn__facility__stable`、`art.liuyun_sword.xp` → `art__liuyun_sword__xp`。要讀的鍵必須在 `ink/globals.ink` 宣告；執行前由橋接自動同步。
- 這些變數只讀不寫；要改遊戲狀態一律用 fx 標籤。橋接套用後會回寫同名變數，同一 knot 後面的判斷讀得到新值。
- 不含 `__` 的變數不同步，由呼叫端以 `extra_vars` 傳入：`disciple_name`（預設「燕歸」）、`disciple_pronoun`（預設「他」）、`fight_won`。
- 每次 `start()` 都會重設 Ink 狀態：Ink 內的 `~ x = ...`、拜訪次數只在本次執行內有效，需要留存的一律寫成 `flag.*`。
- 不要用 Ink 的 shuffle、`RANDOM()`：隨機一律在遊戲端以注入的 RNG 處理。

**標籤**（寫在該行文字之後；只有標籤的行會附在下一行文字上）

| 標籤 | 意義 |
|---|---|
| `# fx:add <key> <數值>` | 加減（可為負、小數）；例 `# fx:add favor.lei_zhenyue 5` |
| `# fx:set <key> <值>` | 設定；值可為 `true`/`false`、整數、小數、`"字串"`；可用動態值 `# fx:set flag.x_until {time__month + 3}` |
| `# fight:<enemy_id>` | 過招請求：該行顯示後暫停，遊戲端結算並把勝負寫入 `fight_won`，接著用 `{fight_won: -> win \| -> lose}` 分支 |
| `# speaker:<id>` | 說話者（`master`、`disciple`、六名 NPC 的 id、`bandit` 等），介面據此顯示名牌；同一畫面不混合說話者 |
| `# break` | 從這一行起換新畫面 |
| 其他（如 `# chapter:6`） | 保留給介面，橋接放在 `other` 不處理 |

一個 fx 標籤只放一個效果；同一行可以有多個標籤。

**選項門檻**

- 純門檻（企劃表只有一種結果）：用 Ink 條件選項，不達標時不顯示：`* {attr__charm >= 20} [好言相勸，端上一碗醒酒湯]`。
- 判定（企劃表寫「成功／失敗」）：選項永遠顯示，選後依門檻分支：`{attr__constitution >= 25: 成功段落 - else: 失敗段落}`。
- 選項文字照企劃表原文；需要依性別變化時用變數（`等{disciple_pronoun}自己回來`）。

**畫面與節奏**（00_開發計畫寫作規範）

- 橋接把一個畫面限制為 3 行 × 每行 20 字；超過一行的句子佔多行，超過 60 字的行依句末標點自動切開。撰寫時一行盡量不超過 20 字。
- 每 3–5 個畫面安排一次選擇或過招。主線的「1–2 個抉擇」之外，用只加性格點數（+1）的小選項維持節奏（見企劃矛盾 2）。`tests/story/test_story_content.gd::test_ch06_writing_rules` 可作為檢查範本。
- 敘事視角：以徒弟為主的段落用第三人稱（「師父」「{disciple_name}」）；玩家以師父身分抉擇的事件（如離家出走）用「你」。

## 假設

1. **選項門檻的兩種意義**：企劃表「條件」欄在有「成功／失敗」兩種結果的列（醉漢「出手」根骨 25、官差「替客人遮掩」魅力 30）視為判定（選項常駐、達門檻即成功，不擲骰）；其餘視為門檻（不達標不顯示）。
2. **第 6 章數值**（企劃只寫「影響雷震岳好感」）：出手 +5（膽識 +2、剛毅 +2）、報信 +2（沉靜 +2）、藏貨 +3（狡黠 +2）；三條路都會與馬賊過招，獲勝再 +2 並名聲 +1（05：主線過招每勝一場名聲 +1）。輸了由雷震岳解圍，無額外懲罰（氣血由過招效果決定）。小選項各給一種性格 +1。旗標 `flag.ch06_choice`（1/2/3）、`flag.ch06_won_duel`；已建馬廄時 `flag.zhenyuan_regular`。
3. **事件的延後後果寫成旗標**，由核心模組解讀（見下方旗標表）：例如「下週陸青衫來訪」→ `flag.lu_qingshan_visit_pending`；「夜曇第 2 段延後一季」→ `flag.ye_tan_bond2_after_month = 當月 + 3`；「下週功課全部取消」→ `flag.cancel_slots_next_week = 4`。
4. **效果時機**：fx 效果在橋接讀到該行時立即交給 GameState（畫面顯示前），`screen.effects` 供介面顯示數值變化。
5. **「第 N 章後」= `time.month >= N`**：主線在第 1 週播放、闖蕩在月底，所以當月的闖蕩已在該章之後。「第一年春／夏」= 第 4／7 月；「第二年起」= 13；「第三年起」= 25。西涼城的馬廄提前 = 第 10 月起且有馬廄。
6. **開放條件的「或」**：契約條件只有 AND，地圖用 `unlock_any`（條件組陣列，任一組成立即開放）。
7. **地點分圈**：禿鷲寨、七里烽燧屬第一年近郊（免費）；地貌對應 6 種行程背景 `desert / river / mountain_road / town / ruins / canyon`。
8. **終點**：「第一次造訪」解讀為「尚未攻克（`flag.cleared_<地點>`）」——中途回程或敗退不算造訪過終點。攻克後第三段與前兩段一樣兩條路任選。企劃未指定頭目的地點暫用常見對手，主事件 id 已預留、內容待補（map.json 標 `todo`）。百草谷、天機閣的主事件需對應同行者，否則第三段改為一般路段。
9. **路段選項**：前兩段（及已攻克後的第三段）從地點權重（預設 過招 3、事件 3、探索 3、休整 1；無名古剎過招 1）不重複抽兩種類型；江湖事件槽位全部遇過時不出「事件」。老河灣冬季多一條，標為「冰面」，類型同樣隨機。
10. **探索判定**：`max(身法, 悟性)` + 輕功加成（已學踏沙行 +10、赤焰步 +5，取最高）+ 溫小樓 +10，達到該地「有效險惡度」的建議資質即成功；失敗沒有收穫也沒有懲罰。輕功加成數值為暫定。
11. **收穫數值**（企劃未定，全在 map.json）：過招、探索銀兩依險惡度分 5 級區間；天機閣 ×1.5；探索的草藥、赤崖谷邪派秘笈掉落機率 10%。過招獲勝另得名聲 +1；頭目戰不給一般銀兩，改給攻克獎勵（禿鷲寨《鍛骨功》+名聲 5、七里烽燧《流雲劍》）。
12. **敗退**：過招落敗、或任一段後氣血 ≤ 0 即敗退。本次所得銀兩（不含路費）減半（無條件捨去），路費不退；設 `flag.internal_injury_weeks = 2`（核心 growth 的內傷旗標）；教導方針為慈師（`teach.policy == "kind"`）時師徒情誼 +2。氣血不在此回復（「師父出門接回」的演出與回復由介面／核心處理）。
13. **同行者**：支援資訊放進第一場過招的 context，除非結果回報 `assist_used: false`，否則視為用掉（每趟 1 次）。夜曇在赤崖谷略過第一場非頭目過招（不給收穫）；與當地衝突的同行者（目前只有「夜曇→中州官道」）在第一段多一場過招。赤崖谷「俠義值高」暫定為俠義值 ≥ 40，每段多一場過招。回程（含敗退）後該人物好感 +2。白知秋的藥材加倍只作用在標記 `herb` 的探索物品。雷震岳走鏢 +50%、陸青衫免盤查與懸賞加倍屬事件內容，資料已列在 companions.specials，待江湖事件撰寫時使用。
14. **季節**：險惡度 +1（黃沙嶺、雁門關冬）只影響星數、建議資質與探索門檻；赤崖谷夏季每段開始時氣血 −5；秋季休整 ×1.5（心境 +4.5，保留小數，由 GameState 依鍵型別處理）。
15. **奇遇**：每則一輪一次（`flag.seen_<id>`）；只在探索路段擲骰（3% × 2 = 6%），與探索判定成敗無關；有多則符合時平均抽一則。奇遇效果直接寫在 map.json（文字內容待補，可另設 `enc_` knot）。「已學流雲劍」以 `flag.learned_liuyun_sword` 判斷；秘笈到手以 `flag.manual_<武學id>` 表示（武學 id 與 `data/martial_arts.json` 一致）。
16. **已遇過的事件**：江湖事件槽位與奇遇用 `flag.seen_<id>`；`Story` 跑完事件也會寫入同名旗標（核心 event_scheduler 另有自己的 `events.seen`，兩者並存無衝突）。
17. **`data/events.json` 頂層**為 `{"events": [...]}`（核心的 event_scheduler 兩種都接受）。主線紀錄的固定週次以條件 `time.month == 章`、`time.week == 1` 表示。
18. **主線任務月份**（第 9、18–19、31–35 章）不能自由闖蕩，`story_override(month)` 回傳地點與預定 knot（`act1_ch09` 等，尚未撰寫）。
19. **師父評語**：歸途結算的評語內容待補；`get_summary().comment_knot` 預留 `exp_comment_<completed|returned|defeated>`。
20. **書肆／黑市**：只放資料（輪替清單、價格區間、黑市需邪道值 20），購買流程不在本模組。

## 企劃矛盾

1. **奇遇「只會出現在探索路段」與「探索路段奇遇機率加倍」**（06 江湖地圖）：若只在探索出現，「加倍」沒有比較對象。目前實作：只在探索路段、機率 3% × 2；`encounter_rules.allowed_segment_types` 與 `segment_multiplier` 可調，待企劃確認是「其他路段 3%、探索 6%」還是「只有探索、6%」或「只有探索、3%」。
2. **主線每章「1–2 個抉擇」與「每 3–5 個畫面一次選擇」**（02 撰寫規格 vs 00 寫作規範）：每章約 2,500 字約 40 個畫面，依規範需 8 次以上互動。第 6 章以小選項（只給性格 +1）補足節奏，主抉擇仍只有「出手／報信／藏貨」一個，請企劃確認這種做法。
3. **禿鷲寨第一年春就開放，第 6 章（第一年春末）才有禿鷲寨馬賊劫鏢**：玩家可能在第 4–5 月就剿平山寨（攻克後名聲 +5），之後第 6 章的劫鏢就說不通。可考慮改為第 6 章後開放，或第 6 章依 `flag.cleared_tujiu_fort` 改寫。目前照企劃（第 4 月開放）。
4. **地圖「每過一年向外開放一圈」與部分「或」條件**：赤崖谷「或邪道值 20」、百草谷「或白知秋好感 40」都可能在第一年就開放（西涼城的馬廄提前則有明寫到第一年秋）。目前照字面實作（條件成立即開放）。
5. **官差盤查的觸發已要求店規「江湖規矩」**，店規表又說江湖規矩使「官差盤查事件加倍」，對這則事件沒有意義；另外客人表的「官差」需規模 3 或第二幕，但這則事件的觸發沒有要求官差住店。目前只照事件本身的觸發條件。
6. **徒弟可選性別**（01 人物設定），但事件範例選項文字寫「等他自己回來」：以變數 `disciple_pronoun` 處理，預設「他」時與企劃原文一致。
7. **鳴劍台「第 31–35 章主線赴會時造訪」**，但第 31 章是啟程、第 32 章是半途遇伏，實際到鳴劍台是第 33 章起。`story_months` 暫時全部指向鳴劍台，待主線撰寫時確認第 31–32 章的地點。
8. **赤崖谷「俠義值高時每段多一場過招」與夜曇「赤崖谷少一場過招」**：未說明夜曇是抵銷每段的額外過招，還是整趟少一場。目前為整趟略過第一場一般過招。

## 需要其他模組配合的鍵

讀取（由核心或武學模組寫入）：`state.low_mood_weeks`、`teach.policy`、`inn.policy`、`inn.guest.evil_guest`、`inn.facility.stable`、`inn.facility.secret_cellar`、`flag.learned_<武學id>`（已學會，例：`learned_liuyun_sword`、`learned_tasha_xing`、`learned_chiyan_step`）。

寫入（本模組產生，需核心或其他模組解讀）：

| 旗標 | 來源 | 意義 |
|---|---|---|
| `flag.seen_<事件或奇遇id>` | Story、Expedition | 已發生 |
| `flag.cleared_<地點>`、`flag.visited_<地點>` | Expedition | 已攻克終點／去過 |
| `flag.internal_injury_weeks` | 闖蕩敗退 | 內傷週數（核心 growth 已使用） |
| `flag.manual_<武學id>` | 頭目、探索、奇遇 | 取得秘笈（是否學會由武學模組判斷） |
| `flag.item_herb`、`flag.item_rare_herb` | 探索 | 草藥／珍稀藥材數量（int） |
| `flag.qi_deviation_resist` | 古剎晨鐘 | 走火入魔機率降低的層數（int） |
| `flag.saw_yanmen_stele` | 雁門殘碑 | 第 25 章多一段台詞 |
| `flag.drunkard_regular` | 醉漢鬧事 | 醉漢成為熟客，觸發後續事件 |
| `flag.lu_qingshan_visit_pending` | 夜曇 1 | 下週陸青衫來訪（觸發後請清除） |
| `flag.knows_jade_search`、`flag.met_ye_tan` | 夜曇 1 | 主線旗標：得知她在找雁形玉珮；已結識夜曇 |
| `flag.ye_tan_bond2_after_month` | 夜曇 1 | 夜曇第 2 段最早的月份（延後一季） |
| `flag.cancel_slots_next_week` | 離家出走 | 下週取消的時段數（4 或 2） |
| `flag.runaway_weeks`、`flag.runaway_jianghu_event` | 離家出走 | 離家週數；期間觸發一則江湖事件 |
| `flag.evil_guest_banned_until_month` | 官差盤查 | 邪道中人在此月份前不上門 |
| `flag.ch06_choice`、`flag.ch06_won_duel`、`flag.zhenyuan_regular` | 第 6 章 | 1 出手／2 報信／3 藏貨；過招勝；震遠鏢局成為常客 |

## 測試

`godot --headless --path . -s res://tests/run_tests.gd -- tests/story`

- `test_ink_bridge.gd`：標籤解析、鍵名轉換、畫面切分，以 `tests/story/fixtures/bridge_test.ink`（已編譯為同名 .json）驗證同步、門檻選項、fx 回寫、過招請求。
- `test_story_content.gd`：四則範例事件逐項對照企劃表（選項文字、門檻、成功／失敗、數值）；第 6 章三條路 × 勝負、雷震岳好感、馬廄旗標、寫作節奏。
- `test_expedition.gd`：開放條件、主線月份、路費與馬廄、三段流程與頭目、回程、敗退、季節、同行者、奇遇；假的過招結算器與固定種子。
- `test_map_data.gd`：地圖資料結構與 id 對照。
- `test_integration_core.gd`：核心 `game_state.gd` 存在時，以真正的 GameState 跑第 6 章、四則事件與一趟闖蕩；不存在時略過。
- 測試替身 `tests/story/fake_state.gd`（`FakeState.new(values, emulate_core_defaults)`）。
