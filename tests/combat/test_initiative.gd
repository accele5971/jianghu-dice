## 先手：身法 + 輕功加成；寒江點雪使對手下回合先手判定 -20%。
extends "res://tests/combat/combat_test_base.gd"

func _first(a: Dictionary, b: Dictionary, seed_value: int = 1) -> bool:
	var c = Combat.new(arts, make_rng(seed_value))
	c.start(a, b, {"initiative_jitter": 0.0, "b_policy": fixed({"guard": true})})
	return c.begin_round()["first"]

func test_agility_decides() -> void:
	assert_true(_first(player(50, ["basic_fist.chong_quan"]), dummy(30, 100)), "身法 50 先於 30")
	assert_true(not _first(player(30, ["basic_fist.chong_quan"]), dummy(50, 100)), "身法 30 後於 50")

func test_light_art_bonus() -> void:
	assert_true(not _first(player(30, ["basic_fist.chong_quan"]), dummy(40, 100)), "無輕功時後手")
	var tasha := player(30, ["basic_fist.chong_quan"], 60, {}, {"light_art": "tasha_xing"})
	assert_almost(float(tasha["initiative_bonus"]), 15.0, 0.001, "踏沙行 +15")
	assert_true(_first(tasha, dummy(40, 100)), "踏沙行 30+15 先於 40")
	var chiyan := player(30, ["basic_fist.chong_quan"], 60, {}, {"light_art": "chiyan_step"})
	assert_true(_first(chiyan, dummy(65, 100)), "赤焰步先手極高 30+40 先於 65")

func test_initiative_down_from_hanjiang_dianxue() -> void:
	var c = Combat.new(arts, make_rng())
	c.start(player(45, ["hanzhou_sword.hanjiang_dianxue"]), dummy(50, 300), {"initiative_jitter": 0.0, "b_policy": fixed({"move": "foe.bandit_chop"})})
	assert_true(not c.begin_round()["first"], "第 1 回合對手身法 50 先手")
	c.resolve_round({"move": "hanzhou_sword.hanjiang_dianxue"})
	assert_almost(c.initiative_score("b"), 40.0, 0.001, "對手先手值 50×0.8")
	assert_true(c.begin_round()["first"], "第 2 回合玩家 45 > 40 先手")
	assert_almost(c.initiative_score("b"), 50.0, 0.001, "減益只持續一回合")

func test_tie_broken_by_rng() -> void:
	var a_first := 0
	for i in 40:
		if _first(player(40, ["basic_fist.chong_quan"]), dummy(40, 100), i + 1):
			a_first += 1
	assert_true(a_first > 5 and a_first < 35, "同值時由亂數決定（%d/40）" % a_first)

func test_initiative_order_matters_on_ko() -> void:
	# 先手一擊擊倒時，後手不再出手。
	var c = Combat.new(arts, make_rng())
	c.start(player(40, ["hanzhou_sword.hanjiang_dianxue"]), dummy(10, 30), {"initiative_jitter": 0.0, "b_policy": fixed({"move": "foe.bandit_chop"})})
	c.begin_round()
	c.resolve_round({"move": "hanzhou_sword.hanjiang_dianxue"})
	assert_true(c.is_over(), "擊倒")
	assert_eq(int(c.fighters["a"]["hp"]), 100, "後手來不及出手")
	assert_eq(c.get_result()["winner"], "a", "玩家勝")
