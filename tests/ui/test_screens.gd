## 每個畫面都能用真正的 session 建立（不啟動主流程、不需要顯示）。
extends "res://tests/test_case.gd"

const GameSession = preload("res://scripts/game/game_session.gd")

const SCREENS := ["title", "hub", "schedule", "map", "inn", "stats", "exam"]


class FakeMain:
	extends RefCounted
	var session


func _main():
	var m = FakeMain.new()
	m.session = GameSession.new()
	m.session.new_game("", 4)
	return m


func _build(name: String, m, args: Dictionary = {}) -> Control:
	var s: Control = load("res://scenes/screens/%s.tscn" % name).instantiate()
	Engine.get_main_loop().root.add_child(s)
	s.setup(m, args)
	return s


func test_all_screens_build() -> void:
	var m = _main()
	for name in SCREENS:
		var args := {}
		if name == "map":
			args = {"mode": "expedition"}
		if name == "exam":
			args = {"quarter": {"personality": {"trait_points": {"calm": 6}, "dominant": ["calm"], "locked": false}}, "quarter_no": 1}
		var s := _build(name, m, args)
		assert_true(s.get_child_count() > 0, name + " has children")
		s.free()


func test_schedule_emits_plan() -> void:
	var m = _main()
	var s := _build("schedule", m, {"plan": [{"activity": "rest"}, {"activity": "study"}, {"activity": "meditate"}, {"activity": "chores"}]})
	var got := []
	s.done.connect(func(r): got.append(r))
	s._start_pick(0)
	s._pick_activity("train_attr")
	s._pick_param("attr", "agility")
	s.emit_done(s.plan)
	assert_eq(got.size(), 1, "emitted")
	assert_eq(got[0][0], {"activity": "train_attr", "attr": "agility"}, "slot 0 changed")
	s.free()


func test_duel_screen_plays_to_end() -> void:
	var m = _main()
	var c = m.session.create_duel("drunkard", {})
	var s := _build("duel", m, {"combat": c})
	var guard := 0
	while s.phase != "over" and guard < 60:
		if s.phase == "choose":
			s._act({"move": s.view["moves"][0]["id"]})
		else:
			s._next_round()
		guard += 1
	assert_eq(s.phase, "over", "duel finished")
	assert_true(c.get_result().has("won"), "has result")
	s.free()


func test_inn_screen_builds_kitchen() -> void:
	var m = _main()
	var st = m.session.state
	st.set_value("res.silver", 500)
	var s := _build("inn", m)
	assert_true(m.session.inn.build(st, "kitchen"), "build via core")
	s.rebuild()
	assert_true(st.has_facility("kitchen"), "kitchen built")
	assert_true("cook" in m.session.available_activities(), "cook unlocked")
	s.free()
