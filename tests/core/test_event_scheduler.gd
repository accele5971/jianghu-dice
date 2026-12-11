extends "res://tests/test_case.gd"
## 事件排程：使用測試用事件紀錄（格式同 data/events.json）。

const GameState = preload("res://scripts/core/game_state.gd")
const EventScheduler = preload("res://scripts/core/event_scheduler.gd")


func _rng(seed := 11) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = seed
	return r


func _fixture() -> Array:
	return [
		{"id": "main_06", "category": "main", "conditions": [{"key": "time.month", "eq": 6}, {"key": "time.week", "eq": 2}], "ink_knot": "ch06"},
		{"id": "crisis_sick", "category": "crisis", "conditions": [{"key": "state.fatigue", "gte": 70}], "weight": 1.0},
		{"id": "bond_ye_tan_1", "category": "bond", "activity": "socialize", "conditions": [{"key": "attr.agility", "gte": 25}]},
		{"id": "bond_pei_1", "category": "bond", "conditions": []},
		{"id": "daily_drunkard", "category": "daily", "activity": "chores", "conditions": [{"key": "time.month", "gte": 2}], "once": true, "weight": 1.0},
		{"id": "festival_new_year", "category": "festival", "conditions": [{"key": "time.month", "eq": 2}, {"key": "time.week", "eq": 4}]},
		{"id": "exam", "category": "exam", "conditions": []},
	]


func test_main_has_priority_and_fires_once() -> void:
	var gs = GameState.new()
	var ev = EventScheduler.new(null, _fixture())
	gs.set_value("time.month", 6)
	gs.set_value("time.week", 2)
	gs.set_value("state.fatigue", 80)
	var r: Dictionary = ev.pick_slot_event(gs, "chores", _rng())
	assert_eq(r.get("id"), "main_06", "main first")
	r = ev.pick_slot_event(gs, "chores", _rng())
	assert_eq(r.get("id"), "crisis_sick", "then crisis")
	r = ev.pick_slot_event(gs, "chores", _rng())
	assert_eq(r.get("id"), "bond_pei_1", "then bond")
	r = ev.pick_slot_event(gs, "chores", _rng())
	assert_true(r.get("id", "") != "main_06" and r.get("id", "") != "crisis_sick", "once events do not repeat")


func test_bond_max_one_per_week() -> void:
	var gs = GameState.new()
	gs.set_value("attr.agility", 30)
	var recs := [
		{"id": "b1", "category": "bond", "conditions": []},
		{"id": "b2", "category": "bond", "conditions": []},
	]
	var ev = EventScheduler.new(null, recs)
	var first: Dictionary = ev.pick_slot_event(gs, "rest", _rng())
	assert_eq(first.get("category"), "bond", "one bond")
	var second: Dictionary = ev.pick_slot_event(gs, "rest", _rng())
	assert_true(second.is_empty(), "second bond blocked this week")
	gs.set_value("time.week", 2)
	var third: Dictionary = ev.pick_slot_event(gs, "rest", _rng())
	assert_eq(third.get("category"), "bond", "next week ok")


func test_activity_filter() -> void:
	var gs = GameState.new()
	gs.set_value("time.month", 3)
	var recs := [{"id": "d", "category": "daily", "activity": "chores", "conditions": [], "once": false}]
	var ev = EventScheduler.new(null, recs)
	assert_true(ev.eligible(gs, recs[0], "chores"), "chores ok")
	assert_true(not ev.eligible(gs, recs[0], "study"), "study filtered")


func test_daily_chance_about_5_percent() -> void:
	var gs = GameState.new()
	var ev = EventScheduler.new(null, [{"id": "d", "category": "daily", "conditions": [], "once": false}])
	var rng := _rng(42)
	var hits := 0
	var n := 20000
	for i in n:
		gs.events["cat_last_week"] = {}
		if not ev.pick_slot_event(gs, "study", rng).is_empty():
			hits += 1
	var rate := float(hits) / n
	assert_true(rate > 0.044 and rate < 0.056, "daily rate %.4f ≈ 0.05" % rate)


func test_cooldown_halves_weight_and_chance() -> void:
	var gs = GameState.new()
	var recs := [{"id": "d", "category": "daily", "conditions": [], "once": false, "weight": 2.0}]
	var ev = EventScheduler.new(null, recs)
	assert_almost(ev.effective_weight(gs, recs[0]), 2.0, 0.0001, "no cooldown")
	ev.mark_fired(gs, recs[0])  # 第 1 週
	assert_almost(ev.effective_weight(gs, recs[0]), 1.0, 0.0001, "same week halved")
	gs.set_value("time.week", 3)  # 2 週後
	assert_almost(ev.effective_weight(gs, recs[0]), 1.0, 0.0001, "2 weeks later still halved")
	gs.set_value("time.week", 4)
	assert_almost(ev.effective_weight(gs, recs[0]), 2.0, 0.0001, "3 weeks later restored")
	# 冷卻中的觸發機率 5% → 2.5%
	var rng := _rng(5)
	var hits := 0
	var n := 40000
	for i in n:
		gs.events["cat_last_week"] = {"daily": gs.get_value("time.abs_week")}
		if not ev.pick_slot_event(gs, "study", rng).is_empty():
			hits += 1
	var rate := float(hits) / n
	assert_true(rate > 0.021 and rate < 0.029, "cooldown rate %.4f ≈ 0.025" % rate)


func test_cooldown_shifts_cross_category_pick() -> void:
	# 外出結交時日常層同時抽日常與江湖事件；日常剛發生過 → 江湖事件權重相對加倍
	var gs = GameState.new()
	var recs := [
		{"id": "d", "category": "daily", "conditions": [], "once": false},
		{"id": "j", "category": "jianghu", "conditions": [], "once": false},
	]
	var ev = EventScheduler.new(null, recs)
	var rng := _rng(9)
	var j := 0
	var n := 6000
	for i in n:
		gs.events["cat_last_week"] = {"daily": gs.get_value("time.abs_week")}
		if ev.weighted_pick(gs, ev.candidates(gs, ["daily", "jianghu"], "socialize"), rng).get("id") == "j":
			j += 1
	var share := float(j) / n
	assert_true(share > 0.63 and share < 0.70, "jianghu share %.3f ≈ 2/3" % share)
	assert_eq(ev.tier_pool("daily", "socialize"), ["daily", "jianghu"], "socialize pool")
	assert_eq(ev.tier_pool("daily", "study"), ["daily"], "study pool")


func test_weighted_distribution() -> void:
	var gs = GameState.new()
	var recs := [
		{"id": "a", "category": "crisis", "conditions": [], "weight": 3.0, "once": false},
		{"id": "b", "category": "crisis", "conditions": [], "weight": 1.0, "once": false},
	]
	var ev = EventScheduler.new(null, recs)
	var rng := _rng(3)
	var a := 0
	for i in 8000:
		if ev.weighted_pick(gs, recs, rng)["id"] == "a":
			a += 1
	assert_true(abs(a / 8000.0 - 0.75) < 0.02, "3:1 weights → 75%")


func test_dated_events() -> void:
	var gs = GameState.new()
	var ev = EventScheduler.new(null, _fixture())
	assert_eq(ev.pick_dated_events(gs, "festival").size(), 0, "not new year yet")
	gs.set_value("time.month", 2)
	gs.set_value("time.week", 4)
	var f: Array = ev.pick_dated_events(gs, "festival")
	assert_eq(f.size(), 1, "除夕 fires")
	assert_eq(ev.pick_dated_events(gs, "festival").size(), 0, "once")
	assert_eq(ev.pick_dated_events(gs, "exam").size(), 1, "exam")
	assert_eq(ev.pick_dated_events(gs, "exam").size(), 1, "exam template repeats")


func test_determinism_with_same_seed() -> void:
	var recs := []
	for i in 30:
		recs.append({"id": "d%d" % i, "category": "daily", "conditions": [], "weight": 1.0 + i % 3})
	var seqs := []
	for k in 2:
		var gs = GameState.new()
		var ev = EventScheduler.new(null, recs)
		var rng := _rng(123)
		var seq := []
		for i in 2000:
			var r: Dictionary = ev.pick_slot_event(gs, "study", rng)
			if not r.is_empty():
				seq.append(r["id"])
		seqs.append(seq)
	assert_eq(seqs[0], seqs[1], "same seed → same events")
	assert_true(seqs[0].size() > 10, "some events fired")


func test_missing_events_file_is_ok() -> void:
	var ev = EventScheduler.new(null, [])
	assert_true(not ev.load_from_file("res://data/__no_such_events.json"), "missing file → false")
	assert_eq(ev.records.size(), 0, "no records")
