## 遊戲流程膠水層：持有所有 core 模組，串起「週 → 月 → 季」的循環與存讀檔。
## 不依賴 Node 或場景，可在 headless 測試中直接使用（見 tests/ui/test_game_session.gd）。
##
## 用法（自動，測試／模擬）：
##   var s = GameSession.new()
##   s.new_game("", 7)                 # 開局設定 id（空字串 = 預設）、亂數種子
##   s.play_week_auto(plan)            # 一次跑完一週（事件、過招、月底闖蕩都自動結算）
##
## 用法（介面逐步）：
##   var begin = s.begin_week(plan)    # begin.events：週初要播放的事件（節慶、主線章節）
##   while s.has_next_slot():
##       var r = s.run_slot()          # r.event 非空時以 s.story 逐步播放（begin_event / story.next_step）
##   var rep = s.end_week()            # 月底時會呼叫 month_end_handler（闖蕩），季末附 quarter 報告
##
## 三個可替換的 Callable（預設為自動版本；介面版見 scripts/ui/main.gd）：
##   fight_handler(enemy_id, ctx) -> combat 結果字典（won、effects…）   闖蕩中的過招
##   event_handler(event_id, ctx) -> {completed, effects, pending?}      闖蕩中的江湖事件
##   month_end_handler(month, settlement) -> 闖蕩摘要字典                  月結之後、季末考校之前
extends RefCounted

const GameState = preload("res://scripts/core/game_state.gd")
const Calendar = preload("res://scripts/core/calendar.gd")
const Schedule = preload("res://scripts/core/schedule.gd")
const Growth = preload("res://scripts/core/growth.gd")
const Inn = preload("res://scripts/core/inn.gd")
const EventScheduler = preload("res://scripts/core/event_scheduler.gd")
const Story = preload("res://scripts/core/story.gd")
const Expedition = preload("res://scripts/core/expedition.gd")
const MartialArts = preload("res://scripts/core/martial_arts.gd")
const Combat = preload("res://scripts/core/combat.gd")

const SAVE_PATH := "user://save_slot1.json"
const SAVE_VERSION := 1

## ---- 介面層的暫定規則（core 沒有提供；見 docs/dev/ui.md「假設」） ----
## 氣血每週開始時回復（企劃只寫「受傷後需靜養」與藥房「回復加倍」，沒有數字）。
const HP_WEEKLY_RECOVERY := 20
const HP_PHARMACY_MULT := 2
## 開局招式配置：基礎拳腳四招（變招需大成才會解鎖，未解鎖時 make_player_fighter 自動略過）。
const DEFAULT_MOVES := ["basic_fist.chong_quan", "basic_fist.tui_zhang", "basic_fist.sao_tui", "basic_fist.lianhuan_sanji"]
const STARTER_ART := "basic_fist"
## 自動闖蕩：氣血低於此值就不出門／中途回程。
const AUTO_EXPEDITION_MIN_HP := 35

var state
var rng: RandomNumberGenerator
var fight_rng: RandomNumberGenerator
var growth
var inn
var events
var calendar
var schedule
var story
var arts
var map_data: Dictionary
var expedition

var disciple_name := "燕歸"
var disciple_pronoun := "他"
var loadout := {}
## 已播過「圓滿」招式 cut-in 的武學 id（每份存檔每門武學只在首次實戰使用時播放；scripts/ui/cutin_rules.gd）。
var cutin_yuanman_seen: Array = []

var fight_handler: Callable
var event_handler: Callable
var month_end_handler: Callable
## 自動模式的選項挑選：choices 陣列 -> index。
var choice_picker: Callable

var last_settlement: Dictionary = {}
var last_expedition: Dictionary = {}
var last_quarter: Dictionary = {}
## 執行紀錄（測試與除錯用）：{"type": ..., ...}
var history: Array = []
var _canceled_this_week := 0


func _init() -> void:
	fight_handler = auto_fight
	event_handler = auto_event
	month_end_handler = auto_month_end
	choice_picker = func(choices: Array) -> int: return 0


# --------------------------------------------------------------------------- #
# 開局、存讀檔
# --------------------------------------------------------------------------- #

func new_game(profile := "", seed := -1) -> void:
	rng = RandomNumberGenerator.new()
	fight_rng = RandomNumberGenerator.new()
	if seed >= 0:
		rng.seed = seed
		fight_rng.seed = seed * 7919 + 1
	else:
		rng.randomize()
		fight_rng.randomize()
	state = GameState.new(profile)
	loadout = {"moves": DEFAULT_MOVES.duplicate(), "inner_art": "", "light_art": "", "misc_arts": []}
	_build_modules()
	history.clear()
	cutin_yuanman_seen = []


func _build_modules() -> void:
	growth = Growth.new()
	inn = Inn.new()
	events = EventScheduler.new()
	calendar = Calendar.new()
	# Schedule 先連線 month_ended（客棧月結），這裡之後連線的闖蕩才會排在月結之後、考校之前。
	schedule = Schedule.new(state, rng, growth, inn, events, calendar)
	calendar.month_ended.connect(_on_month_ended)
	story = Story.new(state)
	arts = MartialArts.load_default()
	map_data = Expedition.load_map()
	expedition = Expedition.new(map_data, state, rng, _dispatch_fight, _dispatch_event)
	expedition.event_records = story.events


func to_dict() -> Dictionary:
	return {
		"version": SAVE_VERSION,
		"state": state.to_dict(),
		# 64 位元亂數狀態存成字串，避免經過 JSON 時失去精度。
		"rng": {"seed": str(rng.seed), "state": str(rng.state)},
		"fight_rng": {"seed": str(fight_rng.seed), "state": str(fight_rng.state)},
		"disciple_name": disciple_name,
		"disciple_pronoun": disciple_pronoun,
		"loadout": loadout.duplicate(true),
		"last_settlement": last_settlement.duplicate(true),
		"cutin_yuanman_seen": cutin_yuanman_seen.duplicate(),
	}


func from_dict(d: Dictionary) -> void:
	rng = RandomNumberGenerator.new()
	fight_rng = RandomNumberGenerator.new()
	rng.seed = str(d.get("rng", {}).get("seed", "0")).to_int()
	rng.state = str(d.get("rng", {}).get("state", "0")).to_int()
	fight_rng.seed = str(d.get("fight_rng", {}).get("seed", "0")).to_int()
	fight_rng.state = str(d.get("fight_rng", {}).get("state", "0")).to_int()
	state = GameState.new()
	state.from_dict(d.get("state", {}))
	disciple_name = str(d.get("disciple_name", disciple_name))
	disciple_pronoun = str(d.get("disciple_pronoun", disciple_pronoun))
	loadout = d.get("loadout", {}).duplicate(true)
	if not loadout.has("moves"):
		loadout["moves"] = DEFAULT_MOVES.duplicate()
	last_settlement = d.get("last_settlement", {}).duplicate(true)
	cutin_yuanman_seen = Array(d.get("cutin_yuanman_seen", [])).duplicate()
	_build_modules()


func save_game(path := SAVE_PATH) -> bool:
	if schedule != null and schedule.week_active:
		return false  # 週中不存檔（時段之間的狀態不在 GameState 內）
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(to_dict(), "\t"))
	f.close()
	return true


func load_game(path := SAVE_PATH) -> bool:
	if not FileAccess.file_exists(path):
		return false
	var d = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not (d is Dictionary):
		return false
	from_dict(d)
	return true


static func has_save(path := SAVE_PATH) -> bool:
	return FileAccess.file_exists(path)


# --------------------------------------------------------------------------- #
# 查詢（介面用）
# --------------------------------------------------------------------------- #

func month() -> int:
	return int(state.get_value("time.month"))


func week() -> int:
	return int(state.get_value("time.week"))


func is_game_over() -> bool:
	return bool(state.game_over)


func extra_vars() -> Dictionary:
	return {"disciple_name": disciple_name, "disciple_pronoun": disciple_pronoun}


## 介面可排的功課（設施不足的不列出）。
func available_activities() -> Array:
	var out: Array = []
	for id in growth.activity_order:
		if growth.is_available(state, id):
			out.append(id)
	return out


func activity_name(id: String) -> String:
	return str(growth.activities.get(id, {}).get("name", id))


## 功課需要的參數："attr"（資質）、"art"（武學）或 ""。
func activity_param_kind(id: String) -> String:
	var a: Dictionary = growth.activities.get(id, {})
	if a.has("choice"):
		return "attr"
	if a.has("art_xp"):
		return "art"
	return ""


func activity_param_options(id: String) -> Array:
	match activity_param_kind(id):
		"attr":
			return growth.choice_attrs(state, id)
		"art":
			return trainable_arts()
	return []


func validate_plan(plan: Array) -> Array:
	return schedule.validate_plan(plan)


## 試算整週排程：在狀態副本上依序執行（不含病倒等隨機因素與事件）。
## 回傳 {"slots": [{activity, gains, fatigue, mood, silver, art_xp, error}], "before": {...}, "after": {...}}
func preview_plan(plan: Array) -> Dictionary:
	var copy = GameState.new()
	copy.from_dict(state.to_dict())
	var g = growth
	g.week_start(copy)
	var watch := ["state.fatigue", "state.mood", "res.silver", "bond.master"]
	var before := {}
	for k in watch:
		before[k] = state.get_value(k)
	var slots: Array = []
	var counts := {}
	for p in plan:
		var act: String = p.get("activity", "")
		var err: String = g.can_do(copy, act, p, counts)
		counts[act] = int(counts.get(act, 0)) + 1
		var row := {"activity": act, "error": err, "gains": {}, "fatigue": 0, "mood": 0, "silver": 0, "art_xp": 0.0}
		var run_act := act if err == "" else str(g.data["forced_rest_activity"])
		var r: Dictionary = g.apply_activity(copy, run_act, p if err == "" else {})
		row["gains"] = r["gains"]
		row["fatigue"] = r["fatigue"]
		row["mood"] = r["mood"]
		row["silver"] = r["silver"]
		row["art_xp"] = r["art_xp"]
		slots.append(row)
	var after := {}
	for k in watch:
		after[k] = copy.get_value(k)
	return {"slots": slots, "before": before, "after": after}


# --------------------------------------------------------------------------- #
# 週循環
# --------------------------------------------------------------------------- #

## 週初。回傳 {"errors", "events": [要在第一個時段前播放的事件紀錄], "canceled": 取消的時段數}。
func begin_week(plan: Array) -> Dictionary:
	var p := _apply_cancellations(plan)
	_recover_hp()
	var begin: Dictionary = schedule.begin_week(p)
	var to_play: Array = []
	for rec in begin.get("festival_events", []):
		if is_event_playable(rec):
			to_play.append(rec)
	# 主線章節：有 events.json 紀錄的由排程器在固定週次挑出；沒有紀錄但已寫好 knot 的在當月第 1 週開頭播放。
	if week() == 1 and story.has_chapter(month()) and _chapter_record(month()).is_empty():
		var knot: String = Story.chapter_knot(month())
		if not _truthy(state.get_value("flag.seen_" + knot)):
			to_play.append({"id": knot, "category": "main", "ink_knot": knot, "chapter": month()})
	history.append({"type": "week_begin", "month": month(), "week": week(), "plan": p})
	return {"errors": begin.get("errors", []), "events": to_play, "canceled": _canceled_this_week}


func has_next_slot() -> bool:
	return schedule.has_next_slot()


## 執行一個時段。r.event 為要播放的事件紀錄（不可播放者會被清空並記在 r.event_skipped）。
func run_slot() -> Dictionary:
	var r: Dictionary = schedule.run_slot()
	var ev: Dictionary = r.get("event", {})
	if not ev.is_empty() and not is_event_playable(ev):
		r["event_skipped"] = ev.get("id", "")
		r["event"] = {}
	history.append({"type": "slot", "month": month(), "week": week(), "activity": r["activity"],
		"planned": r["planned"], "reason": r["replaced_reason"], "event": r["event"].get("id", "")})
	return r


## 週末。月底時：客棧月結 → month_end_handler（闖蕩）→ 季末考校。
func end_week() -> Dictionary:
	last_expedition = {}
	var rep: Dictionary = schedule.end_week()
	if not rep.get("settlement", {}).is_empty():
		last_settlement = rep["settlement"]
	if not rep.get("quarter", {}).is_empty():
		last_quarter = rep["quarter"]
	rep["expedition"] = last_expedition
	history.append({"type": "week_end", "calendar": rep["calendar"]})
	return rep


func _on_month_ended(_st, m: int) -> void:
	# Schedule 的月結處理先執行，結果在 schedule._month_report（core 沒有公開的取用方法）。
	var settlement: Dictionary = schedule._month_report
	last_expedition = {}
	if month_end_handler.is_valid():
		var r = month_end_handler.call(m, settlement)
		if r is Dictionary:
			last_expedition = r
	history.append({"type": "month_end", "month": m, "expedition": last_expedition.get("location_id", ""),
		"outcome": last_expedition.get("outcome", last_expedition.get("skipped", ""))})


## 「下週取消 n 個時段」「離家出走 n 週」：劇情寫入旗標，core 尚未讀取，由這裡改成休息。
func _apply_cancellations(plan: Array) -> Array:
	var p := plan.duplicate(true)
	var cancel := 0
	var runaway := int(_num(state.get_value("flag.runaway_weeks")))
	if runaway > 0:
		cancel = p.size()
		state.set_value("flag.runaway_weeks", runaway - 1)
	var c := int(_num(state.get_value("flag.cancel_slots_next_week")))
	if c > 0:
		cancel = maxi(cancel, c)
		state.set_value("flag.cancel_slots_next_week", 0)
	cancel = mini(cancel, p.size())
	for i in cancel:
		p[i] = {"activity": str(growth.data["forced_rest_activity"])}
	_canceled_this_week = cancel
	return p


func _recover_hp() -> void:
	var amount := HP_WEEKLY_RECOVERY
	if state.has_facility("pharmacy"):
		amount *= HP_PHARMACY_MULT
	state.add_value("state.hp", amount)


func _chapter_record(m: int) -> Dictionary:
	var knot: String = Story.chapter_knot(m)
	for rec in story.events.values():
		if rec.get("ink_knot", "") == knot:
			return rec
	return {}


## 事件是否有 Ink 內容可播（once 的事件已播過則否）。
func is_event_playable(rec: Dictionary) -> bool:
	if rec.is_empty():
		return false
	var knot := str(rec.get("ink_knot", rec.get("id", "")))
	if not story.bridge.has_knot(knot):
		return false
	if rec.get("once", true) and _truthy(state.get_value("flag.seen_" + str(rec.get("id", "")))):
		return false
	return true


## 開始播放一則事件（主線章節一律經由 story.start_chapter）。之後以 story.next_step() 逐步取得畫面。
func begin_event(rec: Dictionary) -> bool:
	if rec.get("category", "") == "main":
		var m := int(rec.get("chapter", month()))
		return story.start_chapter(m, extra_vars())
	return story.start_event(str(rec.get("id", "")), extra_vars())


## 自動播放一則事件（測試）：選項交給 choice_picker，過招交給 auto_fight。
func play_event_auto(rec: Dictionary) -> Dictionary:
	if not begin_event(rec):
		return {"completed": false, "effects": []}
	var out := {"completed": false, "effects": [], "fights": []}
	for _i in 2000:
		var step: Dictionary = story.next_step()
		match step["type"]:
			"choices":
				story.choose(int(choice_picker.call(step["choices"])))
			"fight":
				var res: Dictionary = auto_fight(step["enemy_id"], step["context"])
				out["fights"].append({"enemy_id": step["enemy_id"], "won": res["won"]})
				story.submit_fight_result(res)
			"end":
				out["completed"] = true
				out["effects"] = step["effects"]
				break
	history.append({"type": "event", "id": rec.get("id", ""), "month": month(), "completed": out["completed"]})
	return out


## 一次跑完一週（自動）。回傳 end_week() 的報告，另附 "played"（播放過的事件 id）。
func play_week_auto(plan: Array) -> Dictionary:
	var played: Array = []
	var begin := begin_week(plan)
	for rec in begin["events"]:
		play_event_auto(rec)
		played.append(rec.get("id", ""))
	while has_next_slot():
		var r := run_slot()
		if not r["event"].is_empty():
			play_event_auto(r["event"])
			played.append(r["event"].get("id", ""))
	var rep := end_week()
	rep["played"] = played
	return rep


# --------------------------------------------------------------------------- #
# 過招
# --------------------------------------------------------------------------- #

func state_values_for_combat() -> Dictionary:
	var v := {}
	for k in MartialArts.COMBAT_ATTRS:
		v[k] = float(state.get_value(k))
	v["state.hp"] = int(state.get_value("state.hp"))
	for art_id in arts.art_ids():
		v["art.%s.xp" % art_id] = float(state.get_value("art.%s.xp" % art_id))
	return v


func make_player_fighter(companion_id := "") -> Dictionary:
	var lo := loadout.duplicate(true)
	lo["name"] = disciple_name
	lo["companion"] = companion_id
	return arts.make_player_fighter(state_values_for_combat(), lo)


func make_enemy_fighter(enemy_id: String, ctx: Dictionary = {}) -> Dictionary:
	return arts.make_enemy_fighter(enemy_id, int(ctx.get("risk", 0)))


## 互動過招：建立並開始一場過招，介面以 begin_round / resolve_round 推進，結束後呼叫 get_result()。
func create_duel(enemy_id: String, ctx: Dictionary = {}):
	var c = Combat.new(arts, fight_rng)
	var companion := str(ctx.get("assist", {}).get("companion", ""))
	c.start(make_player_fighter(companion), make_enemy_fighter(enemy_id, ctx), {"allow_spare": true})
	return c


## 自動過招（測試、自動闖蕩）：清楚時出克制招、模糊時依陣營習慣猜。效果由呼叫端套用。
func auto_fight(enemy_id: String, ctx: Dictionary) -> Dictionary:
	var c = Combat.new(arts, fight_rng)
	var companion := str(ctx.get("assist", {}).get("companion", ""))
	var res: Dictionary = c.run_auto(make_player_fighter(companion), make_enemy_fighter(enemy_id, ctx), "faction")
	history.append({"type": "fight", "enemy_id": enemy_id, "won": res["won"], "rounds": res["rounds"]})
	return res


func _dispatch_fight(enemy_id: String, ctx: Dictionary) -> Dictionary:
	var r = fight_handler.call(enemy_id, ctx)
	return r if r is Dictionary else {"won": false, "effects": []}


func _dispatch_event(event_id: String, ctx: Dictionary) -> Dictionary:
	var r = event_handler.call(event_id, ctx)
	return r if r is Dictionary else {"completed": false, "effects": [], "pending": true}


## 學過的武學（core 沒有「已學會」的狀態：以基礎拳腳 + flag.learned_<id> 表示，與 data/map.json 的條件一致）。
func learned_arts() -> Array:
	var out := [STARTER_ART]
	for id in arts.art_ids():
		if id != STARTER_ART and _truthy(state.get_value("flag.learned_" + id)):
			out.append(id)
	return out


## 可練的招式類武學。
func trainable_arts() -> Array:
	var out: Array = []
	for id in learned_arts():
		if str(arts.get_art(id).get("type", "")) == "move":
			out.append(id)
	return out


## 已取得秘笈（flag.manual_<id>）且符合學習條件、尚未學會的武學。
func learnable_arts() -> Array:
	var out: Array = []
	var values := _all_values_for_conditions()
	for id in arts.art_ids():
		if id in learned_arts():
			continue
		if _truthy(state.get_value("flag.manual_" + id)) and arts.can_learn(id, values):
			out.append(id)
	return out


func learn_art(id: String) -> bool:
	if not (id in learnable_arts()):
		return false
	state.set_value("flag.learned_" + id, true)
	var t := str(arts.get_art(id).get("type", ""))
	if t == "inner" and str(loadout.get("inner_art", "")) == "":
		loadout["inner_art"] = id
	elif t == "light" and str(loadout.get("light_art", "")) == "":
		loadout["light_art"] = id
	elif t == "misc":
		loadout["misc_arts"] = Array(loadout.get("misc_arts", [])) + [id]
	refresh_loadout()
	return true


## 自動配置招式欄：剛、柔、快各取威力最高的一招，再依威力補滿 4 格（招式欄編輯介面尚未製作）。
func refresh_loadout() -> void:
	var pool: Array = []
	for id in trainable_arts():
		var xp := float(state.get_value("art.%s.xp" % id))
		for mid in arts.available_moves(id, xp):
			pool.append(arts.get_move(str(mid)))
	pool.sort_custom(func(x, y): return float(x.get("power", 0)) > float(y.get("power", 0)))
	var picked: Array = []
	for cls in MartialArts.CLASS_IDS:
		for m in pool:
			if str(m["class"]) == cls and not (m["full_id"] in picked):
				picked.append(m["full_id"])
				break
	for m in pool:
		if picked.size() >= 4:
			break
		if not (m["full_id"] in picked):
			picked.append(m["full_id"])
	# 還沒解鎖的變招保留在欄位裡，熟練度到了就能用。
	for mid in DEFAULT_MOVES:
		if picked.size() < 4 and not (mid in picked):
			picked.append(mid)
	loadout["moves"] = picked


func _all_values_for_conditions() -> Dictionary:
	var v: Dictionary = state.values.duplicate()
	v["bond.stage"] = state.bond_stage()
	return v


# --------------------------------------------------------------------------- #
# 月底闖蕩
# --------------------------------------------------------------------------- #

## 預設的月底處理：自動闖蕩（測試與模擬）。
func auto_month_end(m: int, _settlement: Dictionary) -> Dictionary:
	if is_game_over():
		return {"skipped": "game_over"}
	var ov: Dictionary = expedition.story_override(m)
	if not ov.is_empty():
		var knot := str(ov.get("ink_knot", ""))
		if story.bridge.has_knot(knot):
			play_event_auto({"id": knot, "category": "main", "ink_knot": knot, "chapter": m})
			return {"skipped": "story_month", "knot": knot, "played": true}
		return {"skipped": "story_month", "knot": knot, "played": false}
	if int(state.get_value("state.hp")) < AUTO_EXPEDITION_MIN_HP:
		return {"skipped": "low_hp"}
	var loc := auto_pick_location()
	if loc == "":
		return {"skipped": "no_location"}
	if not expedition.start(loc, ""):
		return {"skipped": "cannot_start"}
	while not expedition.is_finished():
		expedition.choose_path(0)
		if not expedition.is_finished() and expedition.can_return() and int(state.get_value("state.hp")) < AUTO_EXPEDITION_MIN_HP:
			expedition.return_home()
	var summary: Dictionary = expedition.get_summary()
	history.append({"type": "expedition", "month": m, "location": loc, "outcome": summary.get("outcome", "")})
	return summary


## 自動闖蕩的地點：已開放、付得起路費、險惡度最低者（同星數取未攻克者）。
func auto_pick_location() -> String:
	var best := ""
	var best_score := 1e9
	for loc in expedition.list_locations():
		if not loc["unlocked"]:
			continue
		if not expedition.can_start(loc["id"], "")["ok"]:
			continue
		var score: float = float(loc["risk_stars"]) * 10.0 + (5.0 if loc["cleared"] else 0.0)
		if score < best_score:
			best_score = score
			best = loc["id"]
	return best


## 闖蕩中的江湖事件（自動）：以 Story 跑完；沒有 Ink 內容的事件槽位回傳 pending。
func auto_event(event_id: String, _ctx: Dictionary) -> Dictionary:
	if story.get_event(event_id).is_empty() or not story.bridge.has_knot(str(story.get_event(event_id).get("ink_knot", event_id))):
		return {"completed": true, "effects": [], "pending": true}
	story.resolve_fight = auto_fight
	var r: Dictionary = story.run_event_auto(event_id, choice_picker, extra_vars())
	story.resolve_fight = Callable()
	return r


# --------------------------------------------------------------------------- #
# 客棧、教導方針（季末考校時選定）
# --------------------------------------------------------------------------- #

func set_teaching_policy(policy: String) -> bool:
	return growth.set_teaching_policy(state, policy)


func set_inn_policy(policy: String) -> bool:
	return inn.set_policy(state, policy)


# --------------------------------------------------------------------------- #
# 工具
# --------------------------------------------------------------------------- #

static func _truthy(v) -> bool:
	if v is bool:
		return v
	if v is int or v is float:
		return v != 0
	return false


static func _num(v) -> float:
	if v is int or v is float:
		return float(v)
	if v is bool:
		return 1.0 if v else 0.0
	return 0.0
