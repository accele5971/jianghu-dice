## 傷害 = 威力 × (1 + 資質/100) × 相剋係數 × 熟練度係數；手算值對照。
extends "res://tests/combat/combat_test_base.gd"

func test_formula_hand_values() -> void:
	assert_almost(MartialArts.damage_formula(20, 40, 1.5, 1.0), 42.0, 0.0001, "寒江點雪 身法40 克制 小成")
	assert_almost(MartialArts.damage_formula(20, 40, 0.6, 0.8), 13.44, 0.0001, "被克 初窺")
	assert_almost(MartialArts.damage_formula(12, 20, 1.0, 1.2), 17.28, 0.0001, "同類 大成")
	assert_almost(MartialArts.damage_formula(22, 45, 1.5, 1.4), 66.99, 0.0001, "克制 圓滿")
	assert_almost(MartialArts.damage_formula(20, 40, 1.2, 1.0), 33.6, 0.0001, "同類內力高")

## 玩家身法 40、寒江點雪（快 20）對馬賊力劈華山（剛 15，資質 10）。
## 玩家：20×1.4×1.5×1.0 = 42，寒舟劍法克制連擊 round(42×0.5)=21 → 63。
## 對手：15×1.1×0.6×1.0 = 9.9 → 10。
func test_round_counter_with_combo() -> void:
	var c = Combat.new(arts, make_rng())
	var a := player(40, ["hanzhou_sword.hanjiang_dianxue"])
	var b := dummy(10, 200)
	c.start(a, b, {"initiative_jitter": 0.0, "b_policy": fixed({"move": "foe.bandit_chop"})})
	var view: Dictionary = c.begin_round()
	assert_true(view["first"], "身法高者先手")
	var s: Dictionary = c.resolve_round({"move": "hanzhou_sword.hanjiang_dianxue"})
	assert_eq(s["relation"], "counter", "快克剛")
	assert_eq(int(c.fighters["b"]["hp"]), 137, "對手氣血 200-42-21")
	assert_eq(int(c.fighters["a"]["hp"]), 90, "玩家氣血 100-10")
	assert_almost(float(c.fighters["a"]["inner"]), 34.0, 0.001, "內力 40-8+2")
	assert_almost(float(c.status["b"]["init_down"]), 0.2, 0.0001, "寒江點雪：下回合先手 -20%")

## 同類：玩家內力較高 ×1.2、且先手 ×1.1：12×1.4×1.2×1.1 = 22.176 → 22；對手 15×1.1 = 16.5 → 17。
func test_round_same_class() -> void:
	var c = Combat.new(arts, make_rng())
	c.start(player(40, ["basic_fist.chong_quan"]), dummy(10, 200), {"initiative_jitter": 0.0, "b_policy": fixed({"move": "foe.bandit_chop"})})
	c.begin_round()
	var s: Dictionary = c.resolve_round({"move": "basic_fist.chong_quan"})
	assert_eq(s["relation"], "same", "同類")
	assert_eq(int(c.fighters["b"]["hp"]), 178, "對手氣血 200-22")
	assert_eq(int(c.fighters["a"]["hp"]), 83, "玩家氣血 100-17")

## 熟練度圓滿 ×1.4：沖拳克推手 12×1.4×1.5×1.4 = 35.28 → 35。
func test_round_proficiency_applies() -> void:
	var c = Combat.new(arts, make_rng())
	c.start(player(40, ["basic_fist.chong_quan"], 400), dummy(10, 200), {"initiative_jitter": 0.0, "b_policy": fixed({"move": "foe.bandit_wrap"})})
	c.begin_round()
	c.resolve_round({"move": "basic_fist.chong_quan"})
	assert_eq(int(c.fighters["b"]["hp"]), 165, "對手氣血 200-35")

## 守勢：受到的傷害 ×0.5、回復內力 15（+每回合 2）。力劈華山 15×1.1×1.0×0.5 = 8.25 → 8。
func test_guard_halves_damage_and_restores_inner() -> void:
	var c = Combat.new(arts, make_rng())
	var a := player(40, ["basic_fist.chong_quan"])
	a["inner"] = 10.0
	c.start(a, dummy(10, 200), {"initiative_jitter": 0.0, "b_policy": fixed({"move": "foe.bandit_chop"})})
	c.begin_round()
	c.resolve_round({"guard": true})
	assert_eq(int(c.fighters["a"]["hp"]), 92, "守勢受傷減半")
	assert_almost(float(c.fighters["a"]["inner"]), 27.0, 0.001, "內力 10+15+2")

## 風沙刀法破防：大漠孤煙對守勢不減半 22×1.4 = 30.8 → 31；流雲劍對守勢減半 18×1.4×0.5 = 12.6 → 13。
func test_guard_break() -> void:
	var c = Combat.new(arts, make_rng())
	c.start(player(40, ["fengsha_blade.damo_guyan"]), dummy(10, 200), {"initiative_jitter": 0.0, "b_policy": fixed({"guard": true})})
	c.begin_round()
	c.resolve_round({"move": "fengsha_blade.damo_guyan"})
	assert_eq(int(c.fighters["b"]["hp"]), 169, "破防")
	var c2 = Combat.new(arts, make_rng())
	c2.start(player(40, ["liuyun_sword.xingyun_chuxiu"]), dummy(10, 200), {"initiative_jitter": 0.0, "b_policy": fixed({"guard": true})})
	c2.begin_round()
	c2.resolve_round({"move": "liuyun_sword.xingyun_chuxiu"})
	assert_eq(int(c2.fighters["b"]["hp"]), 187, "一般招式對守勢減半")

## 流雲劍被克時卸去一半：沖拳克行雲出岫 12×1.4×1.5×0.5 = 12.6 → 13；
## 對手被克 18×1.1×0.6 = 11.88 → 12。
func test_liuyun_deflect() -> void:
	var c = Combat.new(arts, make_rng())
	var b := dummy(10, 200, ["liuyun_sword.xingyun_chuxiu"])
	c.start(player(40, ["basic_fist.chong_quan"]), b, {"initiative_jitter": 0.0, "b_policy": fixed({"move": "liuyun_sword.xingyun_chuxiu"})})
	c.begin_round()
	c.resolve_round({"move": "basic_fist.chong_quan"})
	assert_eq(int(c.fighters["b"]["hp"]), 187, "卸去一半")
	assert_eq(int(c.fighters["a"]["hp"]), 88, "流雲劍方被克")
