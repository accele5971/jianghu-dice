## 每週排程（4 個時段）與週／月／季流程的串接。
##
## 逐步介面（介面層在時段之間播放事件）：
##   var s = Schedule.new(state, rng)
##   s.begin_week(plan)          # plan: 4 個 {"activity": id, "attr"?: 資質, "art"?: 武學 id}
##   while s.has_next_slot():
##       var r = s.run_slot()     # r.event 非空時交給劇情模組播放
##   var rep = s.end_week()      # 週末簿記、推進時間；月底客棧月結；季末考校
## 一次跑完：s.run_week(plan)（模擬與測試用）。
##
## 時段的實際功課可能被替換：倒下（疲勞 ≥ 90）後強制休息 4 個時段、
## 疲勞 70–89 時每時段 10% 病倒（本週其餘時段改休息）、條件不符（設施、銀兩、每週上限）改休息。
##
## 月底順序：客棧月結（Schedule 先連線到 calendar.month_ended）→ 其他連到 month_ended 的處理
## （闖蕩）→ 季末考校（quarter_ended）。settle_options 可設定月結選項，例如 {"repair": true}。
extends RefCounted

const GameState = preload("res://scripts/core/game_state.gd")
const Calendar = preload("res://scripts/core/calendar.gd")
const Growth = preload("res://scripts/core/growth.gd")
const Inn = preload("res://scripts/core/inn.gd")
const EventScheduler = preload("res://scripts/core/event_scheduler.gd")

var state
var rng: RandomNumberGenerator
var growth
var inn
var events
var calendar

var settle_options := {}
var plan: Array = []
var slot_index := 0
var week_active := false
var ill_this_week := false
var slot_results: Array = []
var _month_report := {}
var _quarter_report := {}


func _init(state_, rng_: RandomNumberGenerator = null, growth_ = null, inn_ = null, events_ = null, calendar_ = null) -> void:
	state = state_
	rng = rng_ if rng_ != null else RandomNumberGenerator.new()
	growth = growth_ if growth_ != null else Growth.new()
	inn = inn_ if inn_ != null else Inn.new()
	events = events_ if events_ != null else EventScheduler.new()
	calendar = calendar_ if calendar_ != null else Calendar.new()
	calendar.month_ended.connect(_on_month_ended)
	calendar.quarter_ended.connect(_on_quarter_ended)


func slots_per_week() -> int:
	return int(growth.data["calendar"]["slots_per_week"])


## 預先檢查整週排程；回傳 [{slot, activity, error}]（空陣列表示全部可排）。
## 執行時仍會再檢查一次，不合法的時段改為休息。
func validate_plan(p: Array) -> Array:
	var errors := []
	var counts := {}
	if p.size() != slots_per_week():
		errors.append({"slot": -1, "activity": "", "error": "slot_count"})
	for i in p.size():
		var act: String = p[i].get("activity", "")
		var err: String = growth.can_do(state, act, p[i], counts)
		if err != "":
			errors.append({"slot": i, "activity": act, "error": err})
		counts[act] = int(counts.get(act, 0)) + 1
	return errors


## 週初：疲勞自然回落、每月第一週抽住店客人、節慶事件。
func begin_week(p: Array) -> Dictionary:
	plan = p.duplicate(true)
	while plan.size() < slots_per_week():
		plan.append({"activity": growth.data["forced_rest_activity"]})
	slot_index = 0
	slot_results = []
	ill_this_week = false
	week_active = true
	var errors := validate_plan(p)
	growth.week_start(state)
	if int(state.inn["guests_month"]) != int(state.get_value("time.month")):
		inn.roll_guests(state, rng)
	var dated: Array = events.pick_dated_events(state, "festival")
	return {"errors": errors, "festival_events": dated}


func has_next_slot() -> bool:
	return week_active and slot_index < slots_per_week()


func run_slot() -> Dictionary:
	var planned: Dictionary = plan[slot_index]
	var rest_id: String = growth.data["forced_rest_activity"]
	var act: String = planned.get("activity", rest_id)
	var params: Dictionary = planned
	var reason := ""

	if int(state.sched["forced_rest_slots"]) > 0:
		reason = "forced_rest"
	elif ill_this_week:
		reason = "ill"
	elif growth.is_collapsed(state):
		reason = "collapse"
		state.sched["forced_rest_slots"] = int(growth.data["collapse_forced_rest_slots"])
	else:
		var chance: float = growth.illness_chance(state)
		if chance > 0.0 and rng.randf() < chance:
			reason = "illness"
			ill_this_week = true
			state.set_value("state.ill", true)
		else:
			var err: String = growth.can_do(state, act, params)
			if err != "":
				reason = "invalid:" + err

	if reason != "":
		if reason == "forced_rest" or reason == "collapse":
			state.sched["forced_rest_slots"] = int(state.sched["forced_rest_slots"]) - 1
			act = rest_id
		elif reason == "ill" or reason == "illness":
			act = growth.data["illness_replacement_activity"]
		else:
			act = rest_id
		params = {}

	var result: Dictionary = growth.apply_activity(state, act, params)
	var ev: Dictionary = events.pick_slot_event(state, act, rng)
	var out := {
		"slot": slot_index,
		"planned": planned.get("activity", ""),
		"activity": act,
		"replaced_reason": reason,
		"result": result,
		"event": ev,
	}
	slot_results.append(out)
	slot_index += 1
	return out


## 週末：情誼衰減等簿記、推進時間；跨月時客棧月結，季末時考校。
func end_week() -> Dictionary:
	while has_next_slot():
		run_slot()
	week_active = false
	_month_report = {}
	_quarter_report = {}
	var week_rep: Dictionary = growth.week_end(state)
	var cal: Dictionary = calendar.advance_week(state)
	return {
		"slots": slot_results,
		"week": week_rep,
		"calendar": cal,
		"settlement": _month_report,
		"quarter": _quarter_report,
	}


func run_week(p: Array) -> Dictionary:
	var begin := begin_week(p)
	while has_next_slot():
		run_slot()
	var rep := end_week()
	rep["begin"] = begin
	return rep


func _on_month_ended(st, _month: int) -> void:
	_month_report = inn.settle_month(st, rng, settle_options)


func _on_quarter_ended(st, _quarter: int) -> void:
	var g: Dictionary = growth.quarter_end(st)
	var inn_fx: Array = inn.quarter_end(st)
	var exam: Array = events.pick_dated_events(st, "exam")
	_quarter_report = {"personality": g, "inn_policy_effects": inn_fx, "exam_events": exam}
