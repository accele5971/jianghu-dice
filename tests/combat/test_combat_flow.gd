## 點到為止、邪派武學、同行者支援、頭目變招、變招、天機劍譜、中毒、可重現性、結果格式。
extends "res://tests/combat/combat_test_base.gd"

func _effect(r: Dictionary, key: String) -> Dictionary:
	for e in r["effects"]:
		if e["key"] == key:
			return e
	return {}

func test_spare_only_when_ahead_and_adds_chivalry() -> void:
	var c = Combat.new(arts, make_rng())
	c.start(player(40, ["basic_fist.chong_quan"]), dummy(10, 100), {"initiative_jitter": 0.0, "b_policy": fixed({"guard": true})})
	var v: Dictionary = c.begin_round()
	assert_true(not v["can_spare"], "未佔上風不可點到為止")
	c.resolve_round({"spare": true})
	assert_true(not c.is_over(), "不合條件的點到為止視為守勢")
	c.fighters["b"]["hp"] = 40
	v = c.begin_round()
	assert_true(v["can_spare"], "對手氣血 40% 且己方較高")
	c.resolve_round({"spare": true})
	var r: Dictionary = c.get_result()
	assert_eq(r["winner"], "a", "點到為止算勝")
	assert_eq(r["outcome"], "spared", "outcome")
	var e := _effect(r, "align.chivalry")
	assert_true(e.get("op") == "add" and e.get("value") == 2, "俠義值 +2")
	assert_eq(_effect(r, "state.hp")["value"], 100, "回寫氣血")

func test_grapple_subdue_enables_spare() -> void:
	var c = Combat.new(arts, make_rng())
	c.start(player(40, ["shisan_qinna.move1"]), dummy(10, 300), {"initiative_jitter": 0.0, "b_policy": fixed({"move": "foe.bandit_slash"})})
	c.begin_round()
	c.resolve_round({"move": "shisan_qinna.move1"})
	assert_true(c.begin_round()["can_spare"], "十三擒拿手命中後可直接點到為止")

func test_evil_art_effects() -> void:
	var c = Combat.new(arts, make_rng())
	c.start(player(40, ["fenxin_palm.move1"], 60, {"align.evil": 40}), dummy(10, 500), {"initiative_jitter": 0.0, "b_policy": fixed({"move": "foe.bandit_wrap"})})
	c.begin_round()
	c.resolve_round({"move": "fenxin_palm.move1"})
	# 焚心掌：20 × 1.4 × 1.5 × 1.0 × 1.2 = 50.4 → 50
	assert_eq(int(c.fighters["b"]["hp"]), 450, "焚心掌威力 ×1.2")
	# 內傷：對手內力 25 − 4（推手）− 5（內傷）+ 2 = 18
	assert_almost(float(c.fighters["b"]["inner"]), 18.0, 0.001, "內傷扣內力")
	c.begin_round()
	c.resolve_round({"move": "fenxin_palm.move1"})
	c.begin_round()
	c.resolve_round({"yield": true})
	var r: Dictionary = c.get_result()
	assert_eq(r["evil_uses"], 2, "用了兩次")
	assert_eq(_effect(r, "align.evil")["value"], 2, "邪道值 +2")
	assert_eq(_effect(r, "flag.used_evil_art")["value"], true, "初次使用邪派武學旗標")

func test_non_evil_has_no_evil_effect() -> void:
	var c = Combat.new(arts, make_rng())
	var r: Dictionary = c.run_auto(player(40, ["basic_fist.chong_quan"]), dummy(10, 30), "reader")
	assert_true(_effect(r, "align.evil").is_empty(), "正派武學不加邪道值")

func test_companion_assist_once_per_fight() -> void:
	var c = Combat.new(arts, make_rng())
	var a := player(40, ["basic_fist.chong_quan"], 60, {}, {"companion": "lei_zhenyue"})
	c.start(a, dummy(10, 500), {"initiative_jitter": 0.0, "b_policy": fixed({"move": "foe.bandit_wrap"})})
	var v: Dictionary = c.begin_round()
	assert_true(v["can_assist"], "可呼叫同行者")
	c.resolve_round({"guard": true, "assist": true})
	# 雷震岳：剛 24 × (1 + 60/100) × 1.5（克柔）= 57.6 → 58
	assert_eq(int(c.fighters["b"]["hp"]), 442, "同行者剛招一擊")
	v = c.begin_round()
	assert_true(not v["can_assist"], "每場只能一次")
	c.resolve_round({"guard": true, "assist": true})
	assert_eq(int(c.fighters["b"]["hp"]), 442, "第二次無效")
	c.begin_round()
	c.resolve_round({"yield": true})
	assert_true(c.get_result()["assist_used"], "結果標記已支援")

func test_companion_heal() -> void:
	var c = Combat.new(arts, make_rng())
	var a := player(40, ["basic_fist.chong_quan"], 60, {"state.hp": 40}, {"companion": "bai_zhiqiu"})
	c.start(a, dummy(10, 500), {"initiative_jitter": 0.0, "b_policy": fixed({"guard": true})})
	c.begin_round()
	c.resolve_round({"guard": true, "assist": true})
	assert_eq(int(c.fighters["a"]["hp"]), 70, "白知秋治療 +30")

func test_wen_xiaolou_cannot_assist() -> void:
	var c = Combat.new(arts, make_rng())
	c.start(player(40, ["basic_fist.chong_quan"], 60, {}, {"companion": "wen_xiaolou"}), dummy(10, 100), {"b_policy": fixed({"guard": true})})
	assert_true(not c.begin_round()["can_assist"], "溫小樓不出手")

func test_boss_shift_after_half_hp() -> void:
	var c = Combat.new(arts, make_rng())
	var boss: Dictionary = arts.make_enemy_fighter("bandit_chief")
	assert_eq(boss["prefer"], "gang", "寨主原本偏剛")
	c.start(player(40, ["basic_fist.chong_quan"]), boss, {"initiative_jitter": 0.0})
	c.fighters["b"]["hp"] = int(c.fighters["b"]["max_hp"]) / 2 + 5
	c.begin_round()
	c.resolve_round({"move": "basic_fist.chong_quan"})
	assert_true(c.boss_shifted, "氣血過半後變招")
	assert_eq(c.fighters["b"]["prefer"], "kuai", "改出快招")

func test_variant_switches_class_when_countered() -> void:
	var c = Combat.new(arts, make_rng())
	var a := player(40, ["hanzhou_sword.yanhui_hanzhou"], 180)
	assert_eq(a["moves"], ["hanzhou_sword.yanhui_hanzhou"], "大成可裝變招")
	c.start(a, dummy(10, 300), {"initiative_jitter": 0.0, "b_policy": fixed({"move": "foe.bandit_wrap"})})
	c.begin_round()
	var s: Dictionary = c.resolve_round({"move": "hanzhou_sword.yanhui_hanzhou"})
	assert_eq(s["classes"]["a"], "rou", "快招遇柔，變為柔")
	assert_eq(s["relation"], "same", "化被克為同類")

func test_tianji_choose_class() -> void:
	var c = Combat.new(arts, make_rng())
	c.start(player(40, ["tianji_sword.move1"], 60, {"flag.half_formula": true}), dummy(10, 300), {"initiative_jitter": 0.0, "b_policy": fixed({"move": "foe.bandit_wrap"})})
	c.begin_round()
	var s: Dictionary = c.resolve_round({"move": "tianji_sword.move1", "class": "gang"})
	assert_eq(s["classes"]["a"], "gang", "自選類別")
	assert_eq(s["relation"], "counter", "剛克柔")

func test_poison_ticks() -> void:
	var c = Combat.new(arts, make_rng())
	c.start(player(40, ["bixie_needle.xiewei_zhen"]), dummy(10, 300), {"initiative_jitter": 0.0, "b_policy": fixed({"guard": true})})
	c.begin_round()
	c.resolve_round({"move": "bixie_needle.xiewei_zhen"})
	# 14 × 1.4 × 1.0 × 0.5（守勢）= 9.8 → 10，再中毒 4
	assert_eq(int(c.fighters["b"]["hp"]), 286, "命中 + 首回合毒")
	c.begin_round()
	c.resolve_round({"guard": true})
	assert_eq(int(c.fighters["b"]["hp"]), 282, "持續扣血")

func test_drain_inner() -> void:
	var c = Combat.new(arts, make_rng())
	c.start(player(40, ["chunshui_palm.chunshui_chusheng"]), dummy(10, 300), {"initiative_jitter": 0.0, "b_policy": fixed({"guard": true})})
	c.begin_round()
	c.resolve_round({"move": "chunshui_palm.chunshui_chusheng"})
	# 對手內力 25：守勢 +15 封頂 25 前先被扣 8 → 17 + 15 = 25（封頂）；改看未守勢情形
	var c2 = Combat.new(arts, make_rng())
	c2.start(player(40, ["chunshui_palm.chunshui_chusheng"]), dummy(10, 300), {"initiative_jitter": 0.0, "b_policy": fixed({"move": "foe.bandit_slash"})})
	c2.begin_round()
	c2.resolve_round({"move": "chunshui_palm.chunshui_chusheng"})
	# 25 − 4（快刀斬）− 8（春水綿掌）+ 2 = 15
	assert_almost(float(c2.fighters["b"]["inner"]), 15.0, 0.001, "春水綿掌扣內力")

func test_unaffordable_move_becomes_guard() -> void:
	var c = Combat.new(arts, make_rng())
	var a := player(40, ["fengsha_blade.damo_guyan"])
	a["inner"] = 3.0
	c.start(a, dummy(10, 300), {"initiative_jitter": 0.0, "b_policy": fixed({"guard": true})})
	c.begin_round()
	var s: Dictionary = c.resolve_round({"move": "fengsha_blade.damo_guyan"})
	assert_true(s["actions"]["a"].get("guard", false), "內力不足改為守勢")

func test_same_seed_is_reproducible() -> void:
	var r1: Dictionary = Combat.new(arts, make_rng(99)).run_auto(player(30, ["basic_fist.chong_quan", "basic_fist.tui_zhang", "basic_fist.sao_tui"]), arts.make_enemy_fighter("sand_wolf"), "random")
	var r2: Dictionary = Combat.new(arts, make_rng(99)).run_auto(player(30, ["basic_fist.chong_quan", "basic_fist.tui_zhang", "basic_fist.sao_tui"]), arts.make_enemy_fighter("sand_wolf"), "random")
	assert_eq(r1["log"], r2["log"], "同種子同結果")
	assert_eq(r1["rounds"], r2["rounds"], "回合數")

func test_result_shape() -> void:
	var r: Dictionary = Combat.new(arts, make_rng(5)).run_auto(player(30, ["basic_fist.chong_quan", "basic_fist.tui_zhang", "basic_fist.sao_tui"]), arts.make_enemy_fighter("thug"), "reader")
	for k in ["winner", "outcome", "rounds", "log", "history", "xp_gains", "effects", "hp", "assist_used", "evil_uses", "spared", "enemy_id"]:
		assert_true(r.has(k), "結果含 " + k)
	assert_true(r["winner"] in ["a", "b", "draw"], "winner")
	assert_true(r["log"].size() >= r["rounds"] * 2, "每回合至少兩行文字")
	for e in r["effects"]:
		assert_true(e["op"] in ["add", "set"], "效果格式 op")
		assert_true(str(e["key"]).contains("."), "效果鍵")
