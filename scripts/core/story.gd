## 劇情：事件紀錄（data/events.json）與 Ink 故事（ink/build/main.json）的入口。
##
## 事件的「挑選」由核心模組的 event_scheduler 負責；這裡只提供查詢、條件檢查與執行：
##   var story = Story.new(game_state)
##   story.start_event("daily_drunkard", {"disciple_name": "燕歸"})
##   var step = story.next_step()   # 同 InkBridge.next_step()；過招見 resolve_fight
##
## resolve_fight（可選）：Callable(enemy_id, context) -> {won, effects}。
## 設定後 next_step() 會自動結算過招並回傳 {"type":"fight", ..., "result": result}，
## 未設定時由介面呼叫 submit_fight_result()。
extends RefCounted

const InkBridge = preload("res://scripts/core/ink_bridge.gd")
const EVENTS_PATH := "res://data/events.json"
const STORY_PATH := "res://ink/build/main.json"
## 一年一幕、每月一章（02_主線劇情：knot 依幕與章命名，例如 act1_ch01）。
const MONTHS_PER_ACT := 12

var bridge = InkBridge.new()
var state = null
var resolve_fight: Callable
var events: Dictionary = {}
var errors: Array = []
var _current_event := ""


func _init(game_state = null, events_path := EVENTS_PATH, story_path := STORY_PATH) -> void:
	state = game_state
	bridge.attach_state(game_state)
	if events_path != "":
		load_events(events_path)
	if story_path != "":
		if not bridge.load_story_file(story_path):
			errors.append_array(bridge.errors)


func load_events(path: String) -> bool:
	var data = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not (data is Dictionary) or not data.has("events"):
		errors.append("bad events file: " + path)
		return false
	events.clear()
	for rec in data["events"]:
		events[rec["id"]] = rec
	return true


func get_event(id: String) -> Dictionary:
	return events.get(id, {})


## category / activity 為空字串時不篩選。
func list_events(category := "", activity := "") -> Array:
	var out: Array = []
	for rec in events.values():
		if category != "" and rec.get("category", "") != category:
			continue
		if activity != "" and rec.get("activity", "") != activity:
			continue
		out.append(rec)
	return out


## 條件成立且（once 時）尚未發生過。發生過以 flag.seen_<id> 記錄。
func is_event_available(id: String) -> bool:
	var rec := get_event(id)
	if rec.is_empty() or state == null:
		return false
	if rec.get("once", false) and _truthy(state.get_value(seen_key(id))):
		return false
	var conds: Array = rec.get("conditions", [])
	return conds.is_empty() or state.check_conditions(conds)


static func seen_key(event_id: String) -> String:
	return "flag.seen_" + event_id


## 第 n 章（= time.month）的 knot 名稱：1 → act1_ch01，6 → act1_ch06，13 → act2_ch13。
static func chapter_knot(month: int) -> String:
	return "act%d_ch%02d" % [(month - 1) / MONTHS_PER_ACT + 1, month]


func has_chapter(month: int) -> bool:
	return bridge.has_knot(chapter_knot(month))


func start_event(id: String, extra_vars: Dictionary = {}) -> bool:
	var rec := get_event(id)
	if rec.is_empty():
		errors.append("unknown event: " + id)
		return false
	if not bridge.start(rec.get("ink_knot", id), extra_vars):
		errors.append_array(bridge.errors)
		return false
	_current_event = id
	return true


func start_chapter(month: int, extra_vars: Dictionary = {}) -> bool:
	var knot := chapter_knot(month)
	for rec in events.values():
		if rec.get("ink_knot", "") == knot:
			return start_event(rec["id"], extra_vars)
	_current_event = ""
	return bridge.start(knot, extra_vars)


func next_step() -> Dictionary:
	var step: Dictionary = bridge.next_step()
	if step["type"] == "fight" and resolve_fight.is_valid():
		var result: Dictionary = resolve_fight.call(step["enemy_id"], step["context"])
		bridge.submit_fight_result(result)
		step["result"] = result
	elif step["type"] == "end" and _current_event != "":
		_mark_seen(_current_event)
		_current_event = ""
	return step


func choose(index: int) -> bool:
	return bridge.choose(index)


func submit_fight_result(result: Dictionary) -> bool:
	return bridge.submit_fight_result(result)


## 給闖蕩模組的 run_event：以 Ink 跑完一則事件（選項由 choice_picker 決定，測試／自動模擬用）。
## 介面版應改為逐步顯示；回傳 {completed, effects}。
func run_event_auto(event_id: String, choice_picker: Callable, extra_vars: Dictionary = {}) -> Dictionary:
	if not start_event(event_id, extra_vars):
		return {"completed": false, "effects": [], "pending": true}
	var out: Dictionary = bridge.run_auto(choice_picker, resolve_fight)
	_mark_seen(event_id)
	_current_event = ""
	return {"completed": out["ended"], "effects": out["effects"]}


func _mark_seen(id: String) -> void:
	if state != null:
		state.apply_effects([{"op": "set", "key": seen_key(id), "value": true}])


static func _truthy(v) -> bool:
	if v is bool:
		return v
	if v is int or v is float:
		return v != 0
	return false
