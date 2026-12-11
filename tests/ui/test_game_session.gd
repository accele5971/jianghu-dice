## game_session.gd 的 headless 測試：不載入場景，自動玩數個月。
extends "res://tests/test_case.gd"

const GameSession = preload("res://scripts/game/game_session.gd")


func _plan_for(s) -> Array:
	if int(s.state.get_value("state.fatigue")) >= 45:
		return [{"activity": "rest"}, {"activity": "meditate"}, {"activity": "study"}, {"activity": "chores"}]
	return [
		{"activity": "train_attr", "attr": "agility"},
		{"activity": "train_art", "art": "basic_fist"},
		{"activity": "master_guidance", "attr": "agility"},
		{"activity": "chores"},
	]


func _play_months(s, months: int) -> Array:
	var reports: Array = []
	for _i in months * 4:
		if s.is_game_over():
			break
		reports.append(s.play_week_auto(_plan_for(s)))
	return reports


func test_new_game_starts_month_one() -> void:
	var s = GameSession.new()
	s.new_game("", 1)
	assert_eq(s.month(), 1, "month")
	assert_eq(s.week(), 1, "week")
	assert_eq(int(s.state.get_value("res.silver")), 100, "silver")
	assert_eq(s.loadout["moves"].size(), 4, "default loadout")
	assert_true(s.available_activities().has("train_attr"), "activities listed")
	assert_true(not s.available_activities().has("cook"), "cook needs kitchen")


func test_plays_seven_months_with_chapter_six() -> void:
	var s = GameSession.new()
	s.new_game("", 7)
	var reports := _play_months(s, 7)
	assert_eq(s.month(), 8, "after 7 months")
	assert_eq(s.state.get_value("flag.seen_act1_ch06"), true, "chapter 6 played")
	var ch6_month := -1
	var month_ends := 0
	var expeditions := 0
	for h in s.history:
		if h["type"] == "event" and h["id"] == "act1_ch06":
			ch6_month = h["month"]
			assert_true(h["completed"], "chapter 6 completed")
		if h["type"] == "month_end":
			month_ends += 1
		if h["type"] == "expedition":
			expeditions += 1
	assert_eq(ch6_month, 6, "chapter 6 in month 6")
	assert_eq(month_ends, 7, "7 month ends")
	assert_true(expeditions >= 3, "expeditions ran: %d" % expeditions)
	assert_true(int(s.state.get_value("flag.ch06_choice")) in [1, 2, 3], "ch06 choice flag")
	var settlements := 0
	var quarters := 0
	for r in reports:
		if not r["settlement"].is_empty():
			settlements += 1
		if not r["quarter"].is_empty():
			quarters += 1
	assert_eq(settlements, 7, "inn settled monthly")
	assert_eq(quarters, 2, "two quarter exams (month 3, 6)")
	assert_true(float(s.state.get_value("attr.agility")) > 18.0, "agility grew")
	assert_true(float(s.state.get_value("art.basic_fist.xp")) > 0.0, "art xp grew")
	assert_eq(s.story.bridge.errors, [], "no ink errors")


func test_save_load_roundtrip_is_deterministic() -> void:
	var a = GameSession.new()
	a.new_game("nimble", 11)
	_play_months(a, 2)
	var path := "user://test_session_save.json"
	assert_true(a.save_game(path), "saved")
	var b = GameSession.new()
	assert_true(b.load_game(path), "loaded")
	assert_eq(b.month(), a.month(), "month restored")
	assert_eq(JSON.stringify(b.state.to_dict()), JSON.stringify(a.state.to_dict()), "state restored")
	# 兩邊繼續玩一個月，結果相同（亂數狀態也存回來了）
	_play_months(a, 1)
	_play_months(b, 1)
	assert_eq(JSON.stringify(b.state.to_dict()), JSON.stringify(a.state.to_dict()), "same future after load")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func test_preview_matches_actual_week() -> void:
	var s = GameSession.new()
	s.new_game("", 3)
	var plan := [
		{"activity": "train_attr", "attr": "constitution"},
		{"activity": "study"},
		{"activity": "meditate"},
		{"activity": "chores"},
	]
	var pv: Dictionary = s.preview_plan(plan)
	assert_eq(pv["slots"].size(), 4, "4 slots previewed")
	assert_eq(s.month(), 1, "preview does not advance time")
	s.begin_week(plan)
	while s.has_next_slot():
		s.run_slot()
	assert_eq(int(s.state.get_value("state.fatigue")), int(pv["after"]["state.fatigue"]), "fatigue matches preview")
	assert_eq(int(s.state.get_value("res.silver")), int(pv["after"]["res.silver"]), "silver matches preview")


func test_invalid_slot_reported() -> void:
	var s = GameSession.new()
	s.new_game("", 3)
	var errs: Array = s.validate_plan([{"activity": "cook"}, {"activity": "rest"}, {"activity": "rest"}, {"activity": "rest"}])
	assert_eq(errs.size(), 1, "one error")
	assert_eq(errs[0]["error"], "missing_facility", "kitchen missing")


func test_cancel_flag_turns_slots_into_rest() -> void:
	var s = GameSession.new()
	s.new_game("", 5)
	s.state.set_value("flag.cancel_slots_next_week", 2)
	var begin: Dictionary = s.begin_week(_plan_for(s))
	assert_eq(begin["canceled"], 2, "2 canceled")
	var first: Dictionary = s.run_slot()
	assert_eq(first["activity"], "rest", "canceled slot rests")
	assert_eq(int(s.state.get_value("flag.cancel_slots_next_week")), 0, "flag consumed")


func test_interactive_duel_api() -> void:
	var s = GameSession.new()
	s.new_game("", 9)
	var c = s.create_duel("horse_bandit", {})
	var guard := 0
	while not c.is_over() and guard < 40:
		var view: Dictionary = c.begin_round()
		assert_true(view["moves"].size() >= 3, "3+ moves usable")
		c.resolve_round({"move": view["moves"][0]["id"]})
		guard += 1
	var res: Dictionary = c.get_result()
	assert_true(res.has("won"), "result has won")
	assert_true(res["effects"].size() > 0, "result has effects")


func test_learn_art_from_manual() -> void:
	var s = GameSession.new()
	s.new_game("", 5)
	s.state.set_value("flag.manual_liuyun_sword", true)
	assert_true(not ("liuyun_sword" in s.learnable_arts()), "insight 25 < 40")
	s.state.set_value("attr.insight", 45)
	assert_true("liuyun_sword" in s.learnable_arts(), "learnable")
	assert_true(s.learn_art("liuyun_sword"), "learned")
	assert_true("liuyun_sword" in s.trainable_arts(), "trainable")
	var has_liuyun := false
	for m in s.loadout["moves"]:
		if str(m).begins_with("liuyun_sword."):
			has_liuyun = true
	assert_true(has_liuyun, "loadout includes liuyun move")
