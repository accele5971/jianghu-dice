## 讀招清楚機率 = clamp(0.1 + 0.004×悟性 + 0.01×(悟性 − 對手悟性), 0.1, 0.95)；天機算一律清楚。
extends "res://tests/combat/combat_test_base.gd"

func _p(reader_insight: float, opp_insight: float) -> float:
	var c = Combat.new(arts, make_rng())
	return c.clarity_chance({"attrs": {"attr.insight": reader_insight}}, {"attrs": {"attr.insight": opp_insight}})

func test_rule_values() -> void:
	assert_almost(_p(20, 20), 0.18, 0.0001, "悟性 20 對 20")
	assert_almost(_p(45, 45), 0.28, 0.0001, "悟性 45 對 45")
	assert_almost(_p(70, 70), 0.38, 0.0001, "悟性 70 對 70")
	assert_almost(_p(50, 30), 0.5, 0.0001, "悟性 50 對 30")
	assert_almost(_p(10, 70), 0.1, 0.0001, "下限 0.1")
	assert_almost(_p(100, 0), 0.95, 0.0001, "上限 0.95")
	assert_true(_p(60, 40) > _p(40, 40), "悟性越高越清楚")

func test_tianji_calc_always_clear() -> void:
	var a := player(10, ["basic_fist.chong_quan"], 60, {}, {"misc_arts": ["tianji_calc"]})
	assert_true(a["always_clear"], "天機算")
	var c = Combat.new(arts, make_rng())
	c.start(a, dummy(90, 100), {"b_policy": fixed({"move": "foe.bandit_chop"}), "max_rounds": 1000})
	for i in 50:
		var v: Dictionary = c.begin_round()
		assert_true(v.get("clear", false), "第 %d 回合清楚" % (i + 1))
		c.resolve_round({"guard": true})
		c.fighters["a"]["hp"] = 100

func test_empirical_rate_and_text() -> void:
	var a := player(50, ["basic_fist.chong_quan"])
	var b := dummy(30, 100)
	var c = Combat.new(arts, make_rng(42))
	c.start(a, b, {"b_policy": fixed({"move": "foe.bandit_chop"}), "max_rounds": 100000})
	var clear := 0
	var n := 3000
	var move: Dictionary = arts.get_move("foe.bandit_chop")
	for i in n:
		var v: Dictionary = c.begin_round()
		if v["clear"]:
			clear += 1
			assert_eq(v["opponent_class"], "gang", "清楚時顯示類別")
			assert_eq(v["text"], move["text"]["clear"].replace("{actor}", "馬賊").replace("{target}", "燕歸"), "清楚描寫")
		else:
			assert_eq(v["opponent_class"], "", "模糊時不顯示類別")
			assert_eq(v["text"], move["text"]["vague"].replace("{actor}", "馬賊"), "模糊描寫")
		c.resolve_round({"guard": true})
		c.fighters["a"]["hp"] = 100
	assert_almost(float(clear) / n, 0.5, 0.03, "清楚比例約 0.5")
