extends "res://tests/test_case.gd"

const GameState = preload("res://scripts/core/game_state.gd")
const Calendar = preload("res://scripts/core/calendar.gd")

func test_season_and_year() -> void:
	var expect := {1: "winter", 3: "winter", 4: "spring", 6: "spring", 7: "summer", 10: "autumn", 12: "autumn", 13: "winter", 28: "spring", 36: "autumn"}
	for m in expect:
		assert_eq(Calendar.season_of(m), expect[m], "season of %d" % m)
	assert_eq(Calendar.year_of(1), 1, "y1")
	assert_eq(Calendar.year_of(12), 1, "y1 end")
	assert_eq(Calendar.year_of(13), 2, "y2")
	assert_eq(Calendar.year_of(36), 3, "y3")
	assert_eq(Calendar.quarter_of(3), 1, "q1")
	assert_eq(Calendar.quarter_of(4), 2, "q2")
	assert_eq(Calendar.quarter_of(36), 12, "q12")
	assert_true(Calendar.is_quarter_end(30), "month 30 is quarter end")
	assert_true(not Calendar.is_quarter_end(29), "29 not")
	assert_eq(Calendar.absolute_week(2, 1), 5, "abs week")


func test_hooks_order_and_counts() -> void:
	var gs = GameState.new()
	var cal = Calendar.new()
	var order := []
	cal.week_ended.connect(func(_s, m, w): order.append("w%d.%d" % [m, w]))
	cal.month_ended.connect(func(_s, m): order.append("m%d" % m))
	cal.quarter_ended.connect(func(_s, q): order.append("q%d" % q))
	cal.year_ended.connect(func(_s, y): order.append("y%d" % y))
	cal.game_ended.connect(func(_s): order.append("end"))
	gs.set_value("time.month", 12)
	gs.set_value("time.week", 3)
	cal.advance_week(gs)
	assert_eq(gs.get_value("time.week"), 4, "week advanced")
	var rep: Dictionary = cal.advance_week(gs)
	assert_eq(order, ["w12.3", "w12.4", "m12", "q4", "y1"], "hook order")
	assert_true(rep["month_ended"] and rep["quarter_ended"] and rep["year_ended"], "report flags")
	assert_eq(gs.get_value("time.month"), 13, "next month")
	assert_eq(gs.get_value("time.week"), 1, "week reset")


func test_full_game_counts_and_end() -> void:
	var gs = GameState.new()
	var cal = Calendar.new()
	var counts := {"m": 0, "q": 0, "y": 0, "end": 0}
	cal.month_ended.connect(func(_s, _m): counts["m"] += 1)
	cal.quarter_ended.connect(func(_s, _q): counts["q"] += 1)
	cal.year_ended.connect(func(_s, _y): counts["y"] += 1)
	cal.game_ended.connect(func(_s): counts["end"] += 1)
	var weeks := 0
	while not gs.game_over:
		cal.advance_week(gs)
		weeks += 1
	assert_eq(weeks, 144, "36 months x 4 weeks")
	assert_eq(counts, {"m": 36, "q": 12, "y": 3, "end": 1}, "hook counts")
	assert_eq(gs.get_value("time.month"), 36, "stays at 36")
	assert_eq(gs.get_value("time.week"), 4, "stays at week 4")
