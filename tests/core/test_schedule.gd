extends "res://tests/test_case.gd"
## 週排程流程：疲勞回落、倒下、病倒、月結與季末串接。

const GameState = preload("res://scripts/core/game_state.gd")
const Schedule = preload("res://scripts/core/schedule.gd")
const EventScheduler = preload("res://scripts/core/event_scheduler.gd")

const COMMON_WEEK := [
	{"activity": "train_attr", "attr": "agility"},
	{"activity": "train_art", "art": "liuyun_sword"},
	{"activity": "master_guidance", "attr": "agility"},
	{"activity": "meditate"},
]


func _sched(gs, seed := 1, recs := []):
	var r := RandomNumberGenerator.new()
	r.seed = seed
	return Schedule.new(gs, r, null, null, EventScheduler.new(null, recs))


func _skip_guest_roll(gs) -> void:
	gs.inn["guests_month"] = gs.get_value("time.month")


func test_common_week_net_fatigue() -> void:
	var gs = GameState.new()
	var s = _sched(gs)
	s.run_week(COMMON_WEEK)
	assert_eq(gs.get_value("state.fatigue"), 19, "week 1: 0 (−10 夾到 0) + 19")
	s.run_week(COMMON_WEEK)
	assert_eq(gs.get_value("state.fatigue"), 28, "week 2: +9 淨增")
	assert_eq(gs.get_value("time.week"), 3, "time advanced")


func test_validate_plan() -> void:
	var gs = GameState.new()
	var s = _sched(gs)
	var errs: Array = s.validate_plan([
		{"activity": "master_guidance", "attr": "agility"},
		{"activity": "master_guidance", "attr": "agility"},
		{"activity": "cook"},
		{"activity": "dance"},
	])
	var kinds := []
	for e in errs:
		kinds.append(e["error"])
	assert_eq(kinds, ["weekly_limit", "missing_facility", "unknown_activity"], "errors")


func test_invalid_slot_becomes_rest() -> void:
	var gs = GameState.new()
	var s = _sched(gs)
	var rep: Dictionary = s.run_week([
		{"activity": "master_guidance", "attr": "agility"},
		{"activity": "master_guidance", "attr": "agility"},
		{"activity": "study"},
		{"activity": "study"},
	])
	assert_eq(rep["slots"][1]["activity"], "rest", "second guidance → rest")
	assert_eq(rep["slots"][1]["replaced_reason"], "invalid:weekly_limit", "reason")
	assert_eq(gs.get_value("bond.master"), 12, "only one guidance")


func test_collapse_forces_four_rest_slots() -> void:
	var gs = GameState.new()
	gs.set_value("state.fatigue", 100)  # 週初回落後 90 → 倒下
	var s = _sched(gs)
	var rep: Dictionary = s.run_week(COMMON_WEEK)
	var acts := []
	for r in rep["slots"]:
		acts.append(r["activity"])
	assert_eq(acts, ["rest", "rest", "rest", "rest"], "整週休息")
	assert_eq(rep["slots"][0]["replaced_reason"], "collapse", "collapse")
	assert_eq(gs.get_value("state.fatigue"), 0, "90 − 100 → 0")
	assert_eq(gs.sched["forced_rest_slots"], 0, "forced rest consumed")


func test_collapse_mid_week_spills_into_next_week() -> void:
	var gs = GameState.new()
	gs.set_value("state.fatigue", 89)  # 回落後 79；第 1 時段練功 → 91
	_skip_guest_roll(gs)
	# 找一個第 1 時段不會病倒的種子（疲勞 79：每時段 10%）
	var seed := 0
	while true:
		var probe := RandomNumberGenerator.new()
		probe.seed = seed
		if probe.randf() >= 0.1:
			break
		seed += 1
	var s = _sched(gs, seed)
	var rep: Dictionary = s.run_week(COMMON_WEEK)
	var acts := []
	for r in rep["slots"]:
		acts.append(r["activity"])
	assert_eq(acts, ["train_attr", "rest", "rest", "rest"], "倒下後休息")
	assert_eq(gs.sched["forced_rest_slots"], 1, "one forced rest slot carries over")
	_skip_guest_roll(gs)
	rep = s.run_week(COMMON_WEEK)
	assert_eq(rep["slots"][0]["activity"], "rest", "next week slot 1 forced rest")
	assert_eq(rep["slots"][1]["activity"], "train_art", "then normal")


func test_illness_replaces_rest_of_week() -> void:
	var gs = GameState.new()
	gs.set_value("state.fatigue", 85)  # 回落後 75：精疲力竭
	_skip_guest_roll(gs)
	var seed := 0
	while true:
		var probe := RandomNumberGenerator.new()
		probe.seed = seed
		if probe.randf() < 0.1:
			break
		seed += 1
	var s = _sched(gs, seed)
	var rep: Dictionary = s.run_week(COMMON_WEEK)
	assert_eq(rep["slots"][0]["replaced_reason"], "illness", "病倒")
	for r in rep["slots"]:
		assert_eq(r["activity"], "rest", "all rest")
	assert_eq(gs.get_value("state.ill"), true, "ill flag for crisis events")


func test_illness_rate_statistical() -> void:
	var gs = GameState.new()
	var s = _sched(gs, 99)
	var ill := 0
	var n := 5000
	for i in n:
		gs.set_value("state.fatigue", 75)
		s.ill_this_week = false
		s.plan = [{"activity": "study"}]
		s.slot_index = 0
		s.week_active = true
		if s.run_slot()["replaced_reason"] == "illness":
			ill += 1
	var rate := float(ill) / n
	assert_true(rate > 0.085 and rate < 0.115, "illness rate %.3f ≈ 0.10" % rate)


func test_slot_events_returned() -> void:
	var gs = GameState.new()
	gs.set_value("time.month", 6)
	gs.set_value("time.week", 2)
	var recs := [{"id": "main_06", "category": "main", "conditions": [{"key": "time.month", "eq": 6}, {"key": "time.week", "eq": 2}]}]
	var s = _sched(gs, 1, recs)
	var rep: Dictionary = s.run_week(COMMON_WEEK)
	assert_eq(rep["slots"][0]["event"].get("id"), "main_06", "main event at slot 1")
	assert_true(rep["slots"][1]["event"].is_empty(), "not repeated")


func test_month_end_settles_inn_and_quarter_exam() -> void:
	var gs = GameState.new()
	gs.set_value("time.month", 3)
	gs.set_value("time.week", 4)
	var recs := [{"id": "exam", "category": "exam", "conditions": []}]
	var s = _sched(gs, 1, recs)
	var rep: Dictionary = s.run_week([{"activity": "study"}, {"activity": "meditate"}, {"activity": "study"}, {"activity": "meditate"}])
	assert_true(not rep["settlement"].is_empty(), "settled")
	assert_eq(rep["settlement"]["month"], 3, "settled the ending month")
	assert_eq(rep["quarter"]["exam_events"].size(), 1, "exam event")
	assert_eq(rep["quarter"]["personality"]["trait_points"], {"calm": 8}, "慈師 6 + 讀書靜坐過半 2")
	assert_eq(gs.get_value("time.month"), 4, "next month")


func test_expedition_hook_runs_between_settlement_and_exam() -> void:
	var gs = GameState.new()
	gs.set_value("time.month", 3)
	gs.set_value("time.week", 4)
	var s = _sched(gs)
	var order := []
	s.calendar.month_ended.connect(func(st, _m): order.append("expedition silver=%d" % st.get_value("res.silver")))
	s.calendar.quarter_ended.connect(func(_st, _q): order.append("exam"))
	s.run_week([{"activity": "rest"}, {"activity": "rest"}, {"activity": "rest"}, {"activity": "rest"}])
	# 月結（冬季 Lv1：16.8 × 0.7 × 3 = 35 − 10 = +25）在闖蕩之前
	assert_eq(order, ["expedition silver=125", "exam"], "order")


func test_full_three_years_runs() -> void:
	var gs = GameState.new()
	var s = _sched(gs, 5)
	var plans := [
		COMMON_WEEK,
		[{"activity": "rest"}, {"activity": "study"}, {"activity": "chores"}, {"activity": "socialize"}],
	]
	var weeks := 0
	var settlements := 0
	var quarters := 0
	while not gs.game_over:
		var p: Array = plans[1] if gs.get_value("state.fatigue") > 40 else plans[0]
		var rep: Dictionary = s.run_week(p)
		weeks += 1
		if not rep["settlement"].is_empty():
			settlements += 1
		if not rep["quarter"].is_empty():
			quarters += 1
	assert_eq(weeks, 144, "144 weeks")
	assert_eq(settlements, 36, "36 settlements")
	assert_eq(quarters, 12, "12 exams")
	assert_true(gs.trait_locked, "personality locked")
	for a in gs.data["attrs"]:
		var v: float = gs.get_value("attr." + a)
		assert_true(v >= 0.0 and v <= 100.0, a + " in range")
