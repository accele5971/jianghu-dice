## 剛克柔、柔克快、快克剛；係數 1.5 / 0.6 / 1.0（同類內力較高 ×1.2）。
extends "res://tests/combat/combat_test_base.gd"

func test_beats_cycle() -> void:
	assert_true(arts.beats("gang", "rou"), "剛克柔")
	assert_true(arts.beats("rou", "kuai"), "柔克快")
	assert_true(arts.beats("kuai", "gang"), "快克剛")
	assert_true(not arts.beats("rou", "gang"), "柔不克剛")
	assert_true(not arts.beats("kuai", "rou"), "快不克柔")
	assert_true(not arts.beats("gang", "kuai"), "剛不克快")
	for c in ["gang", "rou", "kuai"]:
		assert_true(not arts.beats(c, c), "同類不相克 " + c)
		assert_true(not arts.beats(c, ""), "對守勢無相克 " + c)

func test_full_relation_table() -> void:
	var expected := {
		"gang": {"gang": "same", "rou": "counter", "kuai": "countered"},
		"rou": {"gang": "countered", "rou": "same", "kuai": "counter"},
		"kuai": {"gang": "counter", "rou": "countered", "kuai": "same"},
	}
	for a in expected:
		for b in expected[a]:
			assert_eq(arts.relation(a, b), expected[a][b], "relation %s vs %s" % [a, b])
	assert_eq(arts.relation("gang", ""), "neutral", "vs guard")

func test_counter_of() -> void:
	assert_eq(arts.counter_of("gang"), "kuai", "克剛者")
	assert_eq(arts.counter_of("rou"), "gang", "克柔者")
	assert_eq(arts.counter_of("kuai"), "rou", "克快者")

func test_counter_coefficients() -> void:
	assert_almost(arts.counter_coef("kuai", "gang"), 1.5, 0.0001, "克制")
	assert_almost(arts.counter_coef("gang", "kuai"), 0.6, 0.0001, "被克")
	assert_almost(arts.counter_coef("rou", "rou", 10, 10), 1.0, 0.0001, "同類內力相同")
	assert_almost(arts.counter_coef("rou", "rou", 30, 20), 1.2, 0.0001, "同類內力較高")
	assert_almost(arts.counter_coef("rou", "rou", 20, 30), 1.0, 0.0001, "同類內力較低")
	assert_almost(arts.counter_coef("rou", "", 30, 0), 1.0, 0.0001, "對守勢")

func test_class_attribute_mapping() -> void:
	assert_eq(arts.class_attr("gang"), "attr.constitution", "剛→根骨")
	assert_eq(arts.class_attr("rou"), "attr.insight", "柔→悟性")
	assert_eq(arts.class_attr("kuai"), "attr.agility", "快→身法")
