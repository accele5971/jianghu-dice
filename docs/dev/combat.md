# 武學與過招模組開發筆記

負責檔案：`scripts/core/martial_arts.gd`、`combat.gd`、`combat_ai.gd`、`data/martial_arts.json`、`data/enemies.json`、`tests/combat/`、`tools/sim_combat.gd`。

- 測試：`godot --headless --path . -s res://tests/run_tests.gd -- combat`
- 平衡模擬：`godot --headless --path . -s res://tools/sim_combat.gd -- 4000`（約 5 分鐘）

## 公開介面

三個腳本都沒有 `class_name`，請以 `preload` 使用：

```gdscript
const MartialArts = preload("res://scripts/core/martial_arts.gd")
const Combat = preload("res://scripts/core/combat.gd")
var arts = MartialArts.load_default()           # 讀 data/martial_arts.json + data/enemies.json
var combat = Combat.new(arts, rng)              # rng：注入的 RandomNumberGenerator
```

**MartialArts**（資料與規則查詢）

| 方法 | 說明 |
| --- | --- |
| `make_player_fighter(values, loadout)` | `values` 為共用狀態鍵 → 值的普通字典（`attr.*`、`state.hp`、`art.<id>.xp`…），`loadout` 見下 |
| `make_enemy_fighter(enemy_id, risk = 0)` | `risk` > 0 時依該險惡度換算資質與氣血（超出 1–5 取邊界） |
| `can_learn(art_id, values)` / `check_conditions(values, conditions)` | 以普通字典評估 ARCHITECTURE.md 條件格式 |
| `tier_index(xp)` / `tier_name(xp)` / `proficiency_coef(xp)` / `available_moves(art_id, xp)` | 熟練度 |
| `beats(a, b)` / `relation(a, b)` / `counter_of(c)` / `counter_coef(a, b, my_inner, their_inner)` | 相剋 |
| `damage_formula(power, attr, counter, proficiency, extra = 1)`（static） | 企劃傷害公式 |
| `get_art(id)` / `get_move("art.move")` / `get_enemy(id)` / `get_companion(id)` | 資料 |

`loadout`：`{"moves": ["hanzhou_sword.hanjiang_dianxue", …最多 4 招], "inner_art": "zhishui_heart", "light_art": "tasha_xing", "misc_arts": ["tianji_calc"], "companion": "lei_zhenyue", "name": "燕歸", "power_mult": 1.1, "weapon_mult": {"sword": 1.1}}`。未達熟練度的招式會放進 `locked_moves`，不能使用。招式 id 為 `<武學id>.<招式id>`，對手專用招式為 `foe.<id>`。

**fighter 字典**：`id, name, attrs{attr.constitution, attr.inner_power, attr.agility, attr.insight}, hp, max_hp, inner, max_inner, inner_regen, guard_restore, initiative_bonus, dodge, always_clear, moves[], locked_moves[], art_xp{art_id: xp}, prof_override（對手固定熟練度係數，玩家 -1）, power_mult, weapon_mult, faction, prefer, base_prefer, boss, shift, companion, is_player`。遊戲層也可以自己組，只要有這些鍵。

**Combat**

| 方法 | 說明 |
| --- | --- |
| `start(a, b, options)` | `a` 玩家方、`b` 對手。options：`allow_spare`(true)、`max_rounds`、`initiative_jitter`、`b_policy`（"ai"／策略名／`Callable(view, combat)`，劇情戰可寫死對手出招）、`policy_spare` |
| `begin_round() -> view` | 擲先手、對手暗中選招、產生起勢描寫。view：`round, first, clear, text, opponent_class`（只有清楚時才有）`, opponent_move_name, opponent_name, opponent_style, moves[{id,name,class,class_name,power,cost,variant,affordable}], can_spare, can_assist, companion, hp, max_hp, inner, max_inner, opponent_hp, opponent_max_hp` |
| `resolve_round(action) -> summary` | action：`{"move": id}`、`{"guard": true}`、`{"spare": true}`、`{"yield": true}`；可加 `"assist": true`、天機劍譜加 `"class": "gang"`。summary 含本回合 `lines`（2–3 句文字 + 氣血行）、`classes`、`relation`、`damage`、`hp` |
| `run_auto(a, b, policy = "reader", options)` | 自動打完（闖蕩自動結算、模擬） |
| `get_result()` | 見下 |
| `clarity_chance(reader, opponent)`、`initiative_score(side)`、`estimate_damage(...)` | 規則查詢 |

**結果字典**：`winner`（"a"/"b"/"draw"）、`won`（玩家方勝）、`outcome`（ko／spared／yield／timeout）、`rounds`、`log`（字串陣列）、`history`（每回合摘要）、`xp_gains{art_id: xp}`、`effects`（ARCHITECTURE.md 效果格式：`art.<id>.xp` add、`align.evil` add 與 `flag.used_evil_art` set（用了邪派武學）、`align.chivalry` add（點到為止）、`state.hp` set（戰後氣血））、`hp{a,b}`、`assist_used`、`evil_uses`、`spared`、`boss_shifted`、`enemy_id`、`enemy_faction`、`arts_used`。

**接 expedition.gd 的 `resolve_fight(enemy_id, ctx)`（參考寫法，由遊戲層實作）**：

```gdscript
func resolve_fight(enemy_id: String, ctx: Dictionary) -> Dictionary:
    var values := {}  # 從 GameState.get_value 取 attr.*、state.hp、art.<id>.xp
    var loadout := player_loadout.duplicate()
    loadout["companion"] = ctx.get("assist", {}).get("companion", "")
    var a = arts.make_player_fighter(values, loadout)
    var b = arts.make_enemy_fighter(enemy_id, int(ctx.get("risk", 0)))
    return Combat.new(arts, rng).run_auto(a, b, "faction")   # 互動版改用 begin_round/resolve_round
```

## 假設

企劃沒寫清楚、由本模組選定的做法（數值都在 JSON，可調）：

1. **類別對應資質**：剛→根骨、柔→悟性、快→身法（企劃「招式威力隨…成長」）。內力資質只影響內力上限。
2. **同時出手**：每回合雙方都會出手，依先手順序結算；先手一擊擊倒對手時，後手不再出手。這就是「先手」的主要作用。
3. **先手方在同類對決時佔優勢**：企劃沒給數字，定為同類時先手方傷害 ×1.1（`same_class_initiative_mult`）。
4. **「內力較高者 ×1.2」**：比較的是出招前當下的內力池（不是內力資質），相同時都不加成。這讓守勢回內力在戰術上有意義。
5. **先手值** = 身法 + 輕功加成 + 均勻亂數 0–10（`initiative.jitter`），每回合重擲；同值由亂數決定。寒江點雪的「下回合對手先手判定 −20%」乘在對手的（身法 + 輕功）上。踏沙行 +15、赤焰步 +40（「極高」）。
6. **讀招清楚機率** = clamp(0.1 + 0.004 × 悟性 + 0.01 × (悟性 − 對手悟性), 0.1, 0.95)；天機算一律清楚。清楚時顯示對手招式的清楚起勢與類別，模糊時只顯示模糊起勢。含絕對悟性項的原因見「平衡模擬結果」：資質越高打得越快，要讓讀招方在各級距都約七成，清楚機率必須隨悟性上升。資質相近時約為 18%（20）、22%（30）、28%（45）、32%（55）、38%（70）。
7. **守勢**：不出招、受到的傷害 ×0.5、回復內力 15（心法可加），對守勢的招式相剋係數為 1.0。風沙刀法破防＝無視這個 ×0.5。內力不足或不合法的招式一律當作守勢。
8. **內力**：上限 = 20 + 0.5 × 內力資質 + 心法加成；每回合回 2（心法可加）；止水心經上限 +15、每回合 +3、守勢 +5。
9. **點到為止**：對手氣血 ≤ 50% 且己方氣血比例較高時可選；結束過招並算勝，俠義值 +2（`spare.chivalry`）。十三擒拿手或陸青衫支援命中後，下一回合不論氣血都可點到為止（「制住對手」）。
10. **邪派武學**：焚心掌、血影刀每使用一次邪道值 +1（`evil.per_use`），並設 `flag.used_evil_art = true`，供劇情模組觸發「師父反應」對話。走火入魔屬於修習（養成模組）。
11. **武學特效**：寒舟劍法連擊＝克制時追加一擊，傷害為本擊 50%；流雲劍卸力＝被克時所受傷害 ×0.5；春水綿掌命中扣對手內力 8；碧蠍針中毒每回合 4、持續 3 回合；焚心掌內傷每回合扣對手內力 5、3 回合；血影刀吸取傷害 30% 的氣血；天機劍譜出招時自選類別。武學特效對使用該武學招式的對手也生效（神秘劍客用流雲劍）。
12. **變招（第 4 招）「可在同一回合切換類別」**：解讀為「若這一招會被克制，結算時自動轉成與對手同類」（化被克為同類）。與天機劍譜的「每回合自選類別」區分開。
13. **基礎拳腳**：三招（剛沖拳、柔推掌、快掃腿）開局即可用，不受「初窺只能用第 1 招」限制，變招仍需大成。否則第 1 章「過三招、教會讀招」的教學無法進行（見企劃矛盾 2）。威力 12/11/11，變招 14，皆不耗內力。
14. **原型武學的威力與內力消耗**（寒江點雪 20／8 除外）：14–26、0–13，見 `martial_arts.json`。每門武學 3 招中 2 招為主類別、1 招為其他類別（「以快招為主」），變招為主類別。
15. **人物情誼「第 n 段」的好感門檻**：企劃沒有數字，假設第 n 段在好感 20 × (n − 1)，即第 2 段 20、第 3 段 40（`favor_segment_thresholds`）；同行門檻也是 40。師徒情誼「信任」40、「託付」60 取自養成系統。天機劍譜的多周目旗標命名為 `flag.half_formula`（「半部總訣」），需與劇情模組確認。
16. **同行者支援**：每場過招限一次（闖蕩模組另以每趟次數控制）。支援在其主人出手之後結算，依當回合對手招式算相剋。裴九娘剛 22、雷震岳剛 24、夜曇快 22、陸青衫柔 20 並制住對手，資質分別以 50/60/55/55 計；白知秋治療 30；溫小樓不出手。
17. **對手 AI**：偏好類別權重 0.6、另兩類各 0.2（無偏好時三類均等），選定類別後出該類預估傷害最高的招；付不起任何招式時守勢。頭目在回合結束時氣血 ≤ 50% 就改用 `shift.prefer`（寨主剛→快、神秘劍客柔→快）。
18. **對手數值**：資質 = 險惡度建議資質（20/30/45/55/70）× 各對手的 `attr_profile`；氣血 = 險惡度基準氣血 × `hp_mult`；招式威力 × `power_mult`；熟練度係數固定 1.0。險惡度基準氣血 60/75/125/160/185 與威力乘數 1.1/1.1/1.2/1.1/1.1 為自由參數，依模擬調出。
19. **陣營偏好**：武林盟（巡哨、弟子、鐵衣衛、蒙面人）偏剛；赤焰宮弟子偏快；六扇門偏柔（目前沒有六扇門對手 id）；其餘依地圖表括號：沙狼快、馬賊剛、水賊柔、地痞剛、盜墓賊快、神秘劍客柔、黑市打手快、山賊剛、關外流寇剛、毒蟲快、機關傀儡柔、尋寶江湖人無偏好、醉漢剛。每名對手的招式池都涵蓋剛柔快三類。
20. **頭目**：禿鷲寨寨主、神秘劍客（地點頭目、會改變偏好）。蒙面人是第 8 章劇情戰，設在險惡 3（喬裝的鐵衣衛，第一年夏的徒弟多半打不過），不是頭目；劇情模組可用 `make_enemy_fighter("masked_man", risk)` 調整。
21. **氣血**：玩家上限 100（共用鍵 `state.hp`），戰後以 `state.hp` set 效果回寫；回合上限 30，到上限時以氣血比例判勝負（outcome = timeout）。
22. **對手選招先於讀招**：對手不讀玩家的起勢，只依偏好與隨機。
23. **練武場 +10%、兵器打造**：以 fighter 的 `power_mult`、`weapon_mult{兵器: 倍率}` 傳入，是否套用由遊戲層決定。
24. **非招式武學的附帶數值**（鍛骨功 `growth_mult`、踏沙行 `explore_bonus`、止水心經 `deviation_mult`）只寫在資料裡，供養成與闖蕩模組讀取，本模組不使用。
25. **模擬用徒弟配置**（只影響模擬）：四項過招資質都等於建議資質；險惡 1 只有基礎拳腳三招（經驗 60）；險惡 2 加碧蠍針（經驗 120）；險惡 3–4 為大漠孤煙／行雲出岫／寒江點雪／沖拳＋止水心經（經驗 100／200）；險惡 5 改帶綿裡藏針並加踏沙行（經驗 300）。

## 企劃矛盾

1. **相剋三角**：示意圖未隨匯出保留。文字證據一致：03 範例中快招「寒江點雪」克制「蓄一記重手」（快克剛）；01「方鶴的劍法偏柔，正好克制…以快招為主的寒舟劍法」（柔克快）；循環推得剛克柔。實作為剛克柔、柔克快、快克剛，**沒有發現矛盾**，但請企劃補回示意圖確認。
2. **初窺只能用第 1 招 vs. 開局教學**：開局只會基礎拳腳且熟練度初窺，照規則只有一招剛招，無法「過三招、教會讀招」，也違反「剛柔快各至少一招」的建議。暫以「基礎拳腳三招開局即可用」處理（假設 13），請企劃決定是否改為開局熟練度小成或別的方式。
3. **氣血上限 100 且公式沒有防禦項**：傷害隨資質與熟練度成長，氣血卻固定 100，資質相近的對決回合數會從資質 20 的約 6.6 回合縮到資質 70 的約 2.5 回合；讀招的價值（勝率）也因此隨等級變化。對一般對手可用對手氣血補償（已調），但「資質相近」的對決（同門切磋、第 33 章預賽、最終決戰）無法同時滿足「3–5 回合」或「重要對決 6–8 回合」。需要企劃決定：過招用的氣血是否隨根骨或內功放大，或加入防禦項。
4. **讀招清楚程度只說「悟性越高越明確」**：要讓讀對招的一方在各資質級距都約七成，清楚機率在資質相近時只能是約 18%–38%；也就是說大部分回合是模糊描寫，玩家主要得靠陣營習慣猜招（模擬中「依陣營猜」的玩家勝率約八成以上）。這可能與「讀懂這句話…就是過招的核心樂趣」的期待不同，請企劃確認七成目標與清楚描寫出現頻率的取捨。
5. **「主要出招資質」與「剛柔快均衡配置」**：地圖的建議資質以「主要出招資質」計，但傷害依各招類別的對應資質；只練一項資質的徒弟，另兩類招式會明顯偏弱，與「建議 4 格剛柔快各至少一招」的引導互相拉扯。
6. **陣營好感**：「使用某陣營武學擊敗另一陣營的對手，會影響兩方好感」，但共用狀態鍵沒有陣營好感（只有 6 名人物好感）。本模組只在結果中回報 `arts_used` 與 `enemy_faction`，不產生效果。
7. **對手清單**：ARCHITECTURE.md 的對手 id 沒有蕭正淵、方鶴、六扇門人員；結局系統要求「主資質 60 左右、讀招熟練的玩家約有五成勝算」的蕭正淵決戰目前無法模擬。另外企劃預估「對手約 30 名、對手專用招式約 18 招」，現有 19 名對手共用 13 組招式池（約 37 招、只有起勢文案）。
8. **天機劍譜 vs. 變招**：兩者描述都像「每回合可換類別」，本模組以假設 12 區分；如企劃原意不同需改。
9. **同行者支援次數**：06 寫「在過招中出手支援一次」，地圖模組解讀為每趟闖蕩一次，本模組為每場過招最多一次；兩者可並存（闖蕩模組只在還有次數時傳入同行者）。

## 平衡模擬結果

`tools/sim_combat.gd`，每格 4000 場，固定種子。策略：reader＝描寫清楚時出克制招、模糊時隨意；random＝隨意出手（隨機一類、出該類最強招）；faction＝清楚時克制、模糊時依對手陣營偏好猜。對手方為陣營偏好 AI。

**資質相近（鏡像對戰，雙方資質、招式、熟練度完全相同；對手偏好在剛／柔／快／無之間輪替）**

```
險惡  資質 | reader 勝率 回合 | random 勝率 回合 | faction 勝率 回合
  1    20  |   71.1%  6.56 |   50.4%  6.67 |   88.9%  6.20 |
  2    30  |   70.0%  5.03 |   50.0%  5.10 |   82.0%  4.99 |
  3    45  |   67.9%  3.24 |   49.6%  3.31 |   79.8%  3.24 |
  4    55  |   67.9%  2.57 |   47.3%  2.63 |   79.5%  2.54 |
  5    70  |   72.4%  2.46 |   50.3%  2.51 |   79.7%  2.43 |
  平均 reader  勝率  69.8%
  平均 random  勝率  49.5%
  平均 faction 勝率  82.0%
```

**實際對手（徒弟資質 = 該險惡度建議資質）**

```
對手               險惡 boss 氣血 | reader 勝率 回合 | random 勝率 回合 | faction 勝率 回合
drunkard            1       36 |  100.0%  2.48 |  100.0%  2.72 |  100.0%  2.28 |
horse_bandit        1       60 |   90.1%  4.11 |   81.6%  4.28 |   98.8%  3.79 |
sand_wolf           1       60 |   88.7%  4.10 |   74.5%  4.33 |   98.0%  3.74 |
thug                1       54 |   94.3%  3.69 |   87.4%  3.89 |   99.2%  3.47 |
water_bandit        1       60 |   91.1%  4.13 |   84.7%  4.31 |   99.0%  3.51 |
bandit_chief        2   Y  158 |   76.2%  7.44 |   48.7%  7.49 |   97.3%  6.60 |
black_market_thug   2       75 |   84.6%  4.02 |   69.0%  4.09 |   90.4%  4.30 |
mountain_bandit     2       75 |   89.8%  3.74 |   76.0%  3.95 |   99.5%  3.22 |
mystery_swordsman   2   Y  120 |   65.8%  7.34 |   52.6%  7.09 |   37.2%  8.90 |
tomb_raider         2       75 |   82.2%  4.05 |   69.4%  4.09 |   92.2%  4.36 |
alliance_disciple   3      125 |   93.5%  3.43 |   81.8%  3.79 |   98.1%  2.81 |
alliance_patrol     3      125 |   95.0%  3.40 |   84.7%  3.78 |   98.3%  2.81 |
frontier_raider     3      125 |   93.6%  3.34 |   78.2%  3.79 |   98.6%  2.80 |
masked_man          3      125 |   92.2%  3.41 |   77.8%  3.79 |   98.2%  2.81 |
poison_bug          3      100 |   95.7%  3.06 |   78.0%  3.44 |  100.0%  3.06 |
chiyan_disciple     4      160 |   81.7%  3.75 |   57.3%  3.92 |   98.9%  3.84 |
iron_guard          4      176 |   93.5%  3.64 |   77.6%  4.01 |   98.3%  3.22 |
mech_puppet         5      204 |   86.5%  3.95 |   66.5%  4.16 |   96.3%  3.85 |
treasure_hunter     5      185 |   91.8%  3.64 |   76.2%  3.86 |   91.8%  3.64 |
  reader  一般對手平均回合 3.74（目標 3–5）；頭目平均回合 7.39（目標 6–8）
  random  一般對手平均回合 3.98（目標 3–5）；頭目平均回合 7.29（目標 6–8）
  faction 一般對手平均回合 3.49（目標 3–5）；頭目平均回合 7.75（目標 6–8）
```

| 指標 | reader | random | faction | 目標 |
| --- | --- | --- | --- | --- |
| 鏡像勝率（五級距平均） | 69.8%（66–73%） | 49.5%（47–50%） | 82.0% | 讀對招約 70%、隨意約 50% |
| 一般對手平均回合 | 3.74 | 3.98 | 3.49 | 3–5 |
| 頭目平均回合 | 7.39 | 7.29 | 7.75 | 6–8 |

一般對手平均不含醉漢（日常事件，2.5 回合）與蒙面人（劇情戰）。鏡像對戰回合數隨資質下降（6.6 → 2.5），見企劃矛盾 3。
神秘劍客對「依陣營猜」的玩家特別難（37%）：猜柔出剛招會被流雲劍卸去一半，算是讓玩家換打法的設計點。



**調整紀錄**

- 首輪 random 策略在招式中均勻抽招，因配置中有兩招剛招（其中一招是弱的沖拳）而系統性吃虧（鏡像約 39%）；改為「先抽類別再出最強招」與 AI 對稱後，鏡像回到約 50%。
- 清楚機率只看悟性差時（基準 40%），讀招勝率在資質 20 約 90%、資質 70 約 73%；加入絕對悟性項後各級距都落在 66%–73%。
- 神秘劍客用流雲劍，被克只吃半傷，原本氣血 ×2.4 時讀招方勝率僅約 5%；降為氣血 ×1.6、威力 ×0.5。
- 一般對手：險惡 3–5 原本 2.5–3 回合就結束，提高基準氣血（125/160/185）與威力乘數後落在 3–4 回合。
- 以沙狼、盜墓賊、黑市打手、赤焰宮弟子等偏快對手最難（徒弟先手較少、早期柔招較弱），可視為設計特色或再調。
