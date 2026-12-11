## 事件排程：讀取 data/events.json 的事件紀錄（格式見 ARCHITECTURE.md），決定何時觸發哪一則。
## 本類別只挑選事件，不執行 Ink；挑中的紀錄交給劇情模組播放。
##
## 時段結束：依 growth.json events.slot_order 檢查 主線 → 危機 → 人物情誼（每週最多 1 則）→ 日常，
##           每個時段最多觸發 1 則（第一個有結果的類別）。
## 節慶、考校：pick_dated_events() 依日期條件必定觸發。
## 抽取規則：once 的事件一輪只出現一次；同類別在 cooldown_weeks 週內權重減半
##           （cooldown_affects_chance 時，機率觸發的層級其觸發機率也減半）。
## 隨機數一律用呼叫端傳入的 RandomNumberGenerator。
##
##   const EventScheduler = preload("res://scripts/core/event_scheduler.gd")
##   var ev = EventScheduler.new()              # 自動讀 data/events.json（不存在時為空）
##   var ev2 = EventScheduler.new(null, fixture_records)
##   var rec = ev.pick_slot_event(state, "chores", rng)   # {} 表示無事件
extends RefCounted

const GameState = preload("res://scripts/core/game_state.gd")
const Calendar = preload("res://scripts/core/calendar.gd")

const EVENTS_PATH := "res://data/events.json"

var rules: Dictionary
var records: Array = []


func _init(growth_data = null, event_records = null) -> void:
	var gd = growth_data if growth_data != null else GameState.load_json(GameState.GROWTH_PATH)
	rules = gd["events"]
	if event_records != null:
		load_records(event_records)
	else:
		load_from_file(EVENTS_PATH)


func load_records(recs: Array) -> void:
	records = []
	for r in recs:
		if r is Dictionary and r.has("id") and r.has("category"):
			records.append(r)
		else:
			push_warning("EventScheduler: 略過格式不符的事件紀錄 " + str(r))


## events.json 可以是事件陣列，或 {"events": [...]}。檔案不存在時回傳 false 且不報錯。
func load_from_file(path: String) -> bool:
	if not FileAccess.file_exists(path):
		records = []
		return false
	var d = JSON.parse_string(FileAccess.get_file_as_string(path))
	if d is Dictionary:
		d = d.get("events", [])
	if not (d is Array):
		push_warning("EventScheduler: 無法讀取 " + path)
		records = []
		return false
	load_records(d)
	return true


func get_record(id: String) -> Dictionary:
	for r in records:
		if r["id"] == id:
			return r
	return {}


# --- 判定 ---------------------------------------------------------------

func is_once(record: Dictionary) -> bool:
	if record.has("once"):
		return bool(record["once"])
	return bool(rules["once_default"].get(record["category"], true))


func eligible(state, record: Dictionary, activity := "") -> bool:
	if is_once(record) and state.events["seen"].has(record["id"]):
		return false
	if activity != "" and record.has("activity") and record["activity"] != activity:
		return false
	if activity == "" and record.has("activity") and not (record["category"] in rules["dated_categories"]):
		return false
	return state.check_conditions(record.get("conditions", []))


func in_cooldown(state, category: String) -> bool:
	var last = state.events["cat_last_week"].get(category)
	if last == null:
		return false
	var now: int = state.get_value("time.abs_week")
	return now - int(last) <= int(rules["cooldown_weeks"])


func effective_weight(state, record: Dictionary) -> float:
	var w := float(record.get("weight", 1.0))
	if in_cooldown(state, record["category"]):
		w *= float(rules["cooldown_weight_mult"])
	return w


func mark_fired(state, record: Dictionary) -> void:
	var now: int = state.get_value("time.abs_week")
	state.events["seen"][record["id"]] = true
	state.events["cat_last_week"][record["category"]] = now
	if record["category"] == "bond":
		state.events["bond_week"] = now


func bond_used_this_week(state) -> bool:
	return int(state.events["bond_week"]) == int(state.get_value("time.abs_week"))


## 某一層在這個時段要考慮的類別（例如外出結交時，日常層也會抽江湖事件）。
func tier_pool(tier: String, activity: String) -> Array:
	var pool := [tier]
	var extra: Dictionary = rules["extra_pool_by_activity"].get(tier, {})
	for c in extra.get(activity, []):
		if not (c in pool):
			pool.append(c)
	return pool


func candidates(state, categories: Array, activity := "") -> Array:
	var out := []
	for r in records:
		if r["category"] in categories and eligible(state, r, activity):
			out.append(r)
	return out


## 依權重抽一則（權重已含冷卻減半）。沒有候選時回傳 {}。
func weighted_pick(state, cands: Array, rng: RandomNumberGenerator) -> Dictionary:
	var total := 0.0
	var ws := []
	for r in cands:
		var w := maxf(effective_weight(state, r), 0.0)
		ws.append(w)
		total += w
	if total <= 0.0:
		return {}
	var x := rng.randf() * total
	for i in cands.size():
		x -= ws[i]
		if x < 0.0:
			return cands[i]
	return cands[cands.size() - 1]


# --- 對外 ---------------------------------------------------------------

## 功課時段結束時呼叫。挑中時自動記錄（once／冷卻／情誼每週上限）並回傳紀錄，否則 {}。
func pick_slot_event(state, activity: String, rng: RandomNumberGenerator) -> Dictionary:
	for tier in rules["slot_order"]:
		if tier == "bond" and bond_used_this_week(state):
			continue
		var pool := tier_pool(tier, activity)
		var cands := candidates(state, pool, activity)
		if cands.is_empty():
			continue
		var chance := float(rules["tier_chance"].get(tier, 1.0))
		if chance < 1.0:
			if rules.get("cooldown_affects_chance", false) and in_cooldown(state, tier):
				chance *= float(rules["cooldown_weight_mult"])
			if rng.randf() >= chance:
				continue
		var rec: Dictionary
		if tier == "main":
			rec = cands[0]  # 主線依檔案順序，條件決定固定週次
		else:
			rec = weighted_pick(state, cands, rng)
		if rec.is_empty():
			continue
		mark_fired(state, rec)
		return rec
	return {}


## 節慶與考校：依日期條件必定觸發；回傳所有符合者（依檔案順序）並記錄。
func pick_dated_events(state, category: String) -> Array:
	var out := []
	for r in records:
		if r["category"] == category and eligible(state, r):
			mark_fired(state, r)
			out.append(r)
	return out


## 一般用途：從指定類別依權重抽一則（闖蕩模組抽江湖事件、奇遇時可用）。
## chance < 1 時先擲骰。activity 可省略。
func pick_weighted(state, categories: Array, rng: RandomNumberGenerator, chance := 1.0, activity := "") -> Dictionary:
	var cands := candidates(state, categories, activity)
	if cands.is_empty():
		return {}
	if chance < 1.0 and rng.randf() >= chance:
		return {}
	var rec := weighted_pick(state, cands, rng)
	if not rec.is_empty():
		mark_fired(state, rec)
	return rec
