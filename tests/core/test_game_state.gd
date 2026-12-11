extends "res://tests/test_case.gd"

const GameState = preload("res://scripts/core/game_state.gd")


func test_defaults_follow_design() -> void:
	var gs = GameState.new()
	assert_eq(gs.get_value("state.fatigue"), 0, "fatigue")
	assert_eq(gs.get_value("state.mood"), 50, "mood")
	assert_eq(gs.get_value("state.hp"), 100, "hp")
	assert_eq(gs.get_value("res.silver"), 100, "silver")
	assert_eq(gs.get_value("bond.master"), 10, "bond")
	assert_eq(gs.get_value("inn.level"), 1, "inn level")
	assert_eq(gs.get_value("inn.fame"), 5, "fame")
	assert_eq(gs.get_value("inn.damage"), 0, "damage")
	assert_eq(gs.get_value("favor.ye_tan"), 0, "favor")
	assert_eq(gs.get_value("align.evil"), 0, "evil")
	assert_eq(gs.get_value("trait.calm"), 0, "trait")
	assert_eq(gs.get_value("time.month"), 1, "month")
	assert_eq(gs.get_value("time.week"), 1, "week")
	assert_eq(gs.get_value("inn.policy"), "honest", "inn policy")


func test_default_profile_constitution_low_insight_high() -> void:
	var gs = GameState.new()
	var lo := 100.0
	var hi := 0.0
	for a in gs.data["attrs"]:
		var v: float = gs.get_value("attr." + a)
		lo = minf(lo, v)
		hi = maxf(hi, v)
		assert_true(v >= 10.0 and v <= 25.0, "initial %s in 10–25" % a)
	assert_eq(gs.get_value("attr.constitution"), lo, "constitution lowest")
	assert_eq(gs.get_value("attr.insight"), hi, "insight highest")
	assert_almost(gs.talent["insight"], 1.2, 0.0001, "insight talent")
	assert_almost(gs.talent["constitution"], 0.8, 0.0001, "constitution talent")
	assert_almost(gs.talent["charm"], 1.0, 0.0001, "normal talent")


func test_all_profiles_in_initial_range() -> void:
	var gs = GameState.new()
	for id in gs.data["opening_profiles"]:
		var g2 = GameState.new(id)
		assert_eq(g2.profile_id, id, "profile id")
		for a in g2.data["attrs"]:
			var v: float = g2.get_value("attr." + a)
			assert_true(v >= 10.0 and v <= 25.0, "%s %s in range" % [id, a])
	var nimble = GameState.new("nimble")
	assert_almost(nimble.talent["agility"], 1.2, 0.0001, "nimble agility talent")


func test_clamping() -> void:
	var gs = GameState.new()
	gs.apply_effects([
		{"op": "add", "key": "attr.charm", "value": 200},
		{"op": "add", "key": "state.fatigue", "value": -50},
		{"op": "add", "key": "res.silver", "value": -500},
		{"op": "set", "key": "inn.level", "value": 9},
		{"op": "set", "key": "inn.damage", "value": 5},
		{"op": "add", "key": "bond.master", "value": -30},
		{"op": "add", "key": "trait.cunning", "value": 250},
		{"op": "add", "key": "inn.fame", "value": 500},
	])
	assert_eq(gs.get_value("attr.charm"), 100.0, "attr max")
	assert_eq(gs.get_value("state.fatigue"), 0, "fatigue min")
	assert_eq(gs.get_value("res.silver"), 0, "silver min")
	assert_eq(gs.get_value("inn.level"), 5, "inn level max")
	assert_eq(gs.get_value("inn.damage"), 3, "damage max")
	assert_eq(gs.get_value("bond.master"), 0, "bond min")
	assert_eq(gs.get_value("trait.cunning"), 250, "trait unbounded")
	assert_eq(gs.get_value("inn.fame"), 100, "fame max")


func test_fractional_attr_growth() -> void:
	var gs = GameState.new()
	gs.apply_effects([{"op": "add", "key": "attr.charm", "value": 0.5}])
	assert_almost(gs.get_value("attr.charm"), 15.5, 0.0001, "half point")


func test_dynamic_flags_and_art_xp() -> void:
	var gs = GameState.new()
	assert_eq(gs.get_value("flag.never_set"), false, "missing flag false")
	assert_eq(gs.get_value("art.liuyun_sword.xp"), 0, "missing xp 0")
	var ch: Array = gs.apply_effects([
		{"op": "set", "key": "flag.saw_broken_sword", "value": true},
		{"op": "add", "key": "flag.visits", "value": 2},
		{"op": "add", "key": "flag.visits", "value": 2},
		{"op": "add", "key": "art.liuyun_sword.xp", "value": 15},
		{"op": "add", "key": "art.hanzhou_sword.xp", "value": -5},
	])
	assert_eq(ch.size(), 5, "5 changes")
	assert_eq(gs.get_value("flag.saw_broken_sword"), true, "bool flag")
	assert_eq(gs.get_value("flag.visits"), 4, "int flag counter")
	assert_true(gs.get_value("flag.visits") is int, "int flag stays int")
	assert_almost(gs.get_value("art.liuyun_sword.xp"), 15.0, 0.0001, "xp")
	assert_almost(gs.get_value("art.hanzhou_sword.xp"), 0.0, 0.0001, "xp clamped at 0")


func test_conditions() -> void:
	var gs = GameState.new()
	gs.apply_effects([{"op": "set", "key": "attr.agility", "value": 30}, {"op": "set", "key": "flag.joined_alliance", "value": true}])
	assert_true(gs.check_conditions([{"key": "attr.agility", "gte": 30}, {"key": "flag.joined_alliance", "eq": true}]), "contract example")
	assert_true(not gs.check_conditions([{"key": "attr.agility", "gte": 31}]), "gte fail")
	assert_true(gs.check_conditions([{"key": "attr.agility", "lte": 30}]), "lte")
	assert_true(gs.check_conditions([{"key": "time.month", "eq": 1}, {"key": "time.week", "neq": 2}]), "eq/neq")
	assert_true(gs.check_conditions([]), "empty is true")
	assert_true(not gs.check_conditions([{"key": "flag.missing", "gte": 1}]), "missing flag gte 1")
	assert_true(gs.check_conditions([{"key": "flag.missing", "eq": false}]), "missing flag eq false")
	assert_true(gs.check_conditions([{"key": "time.season", "eq": "winter"}]), "season virtual key")
	assert_true(gs.check_conditions([{"key": "inn.facility.kitchen", "eq": false}]), "facility virtual key")
	assert_true(not gs.check_conditions([{"key": "time.season", "gte": 3}]), "string vs number is false")


func test_virtual_time_keys() -> void:
	var gs = GameState.new()
	gs.set_value("time.month", 13)
	assert_eq(gs.get_value("time.year"), 2, "year")
	assert_eq(gs.get_value("time.season"), "winter", "season")
	assert_eq(gs.get_value("time.quarter"), 5, "quarter")
	gs.set_value("time.month", 4)
	gs.set_value("time.week", 2)
	assert_eq(gs.get_value("time.season"), "spring", "spring")
	assert_eq(gs.get_value("time.abs_week"), 14, "abs week")


func test_bond_stage() -> void:
	var gs = GameState.new()
	assert_eq(gs.get_value("bond.stage"), "stranger", "10 = 陌生")
	gs.set_value("bond.master", 20)
	assert_eq(gs.get_value("bond.stage"), "close", "20 = 親近")
	gs.set_value("bond.master", 80)
	assert_eq(gs.get_value("bond.stage"), "kin", "80 = 如親")


func test_save_roundtrip_through_json() -> void:
	var gs = GameState.new("bold")
	gs.apply_effects([
		{"op": "add", "key": "attr.charm", "value": 3.5},
		{"op": "set", "key": "flag.chapter", "value": 3},
		{"op": "add", "key": "art.liuyun_sword.xp", "value": 42},
		{"op": "set", "key": "inn.level", "value": 3},
		{"op": "set", "key": "time.month", "value": 14},
	])
	gs.inn["facilities"].append("kitchen")
	gs.events["seen"]["daily_drunkard"] = true
	gs.dominant_traits = ["calm"]
	var txt := JSON.stringify(gs.to_dict())
	var g2 = GameState.new()
	g2.from_dict(JSON.parse_string(txt))
	assert_eq(g2.profile_id, "bold", "profile")
	assert_almost(g2.get_value("attr.charm"), 15.5, 0.0001, "charm")
	assert_eq(g2.get_value("inn.level"), 3, "level")
	assert_true(g2.get_value("inn.level") is int, "level is int after JSON")
	assert_eq(g2.get_value("time.month"), 14, "month")
	assert_true(g2.check_conditions([{"key": "flag.chapter", "eq": 3}]), "int flag after JSON")
	assert_almost(g2.get_value("art.liuyun_sword.xp"), 42.0, 0.0001, "xp")
	assert_true(g2.has_facility("kitchen"), "facility")
	assert_true(g2.events["seen"].has("daily_drunkard"), "seen events")
	assert_eq(g2.get_value("trait.dominant"), "calm", "dominant")
	assert_almost(g2.talent["courage"], 1.2, 0.0001, "talent")
