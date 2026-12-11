## 初窺/小成/大成/圓滿：0/60/180/400 經驗，×0.8/1.0/1.2/1.4；實戰每次 +3。
extends "res://tests/combat/combat_test_base.gd"

func test_tier_boundaries() -> void:
	var cases := [[0, 0, "初窺", 0.8], [59, 0, "初窺", 0.8], [60, 1, "小成", 1.0], [179, 1, "小成", 1.0],
		[180, 2, "大成", 1.2], [399, 2, "大成", 1.2], [400, 3, "圓滿", 1.4], [999, 3, "圓滿", 1.4]]
	for cs in cases:
		assert_eq(arts.tier_index(cs[0]), cs[1], "tier index xp=%d" % cs[0])
		assert_eq(arts.tier_name(cs[0]), cs[2], "tier name xp=%d" % cs[0])
		assert_almost(arts.proficiency_coef(cs[0]), cs[3], 0.0001, "coef xp=%d" % cs[0])

func test_move_unlocks() -> void:
	assert_eq(arts.unlocked_slots("hanzhou_sword", 0), [1], "初窺只有第 1 招")
	assert_eq(arts.unlocked_slots("hanzhou_sword", 60), [1, 2, 3], "小成解鎖 2、3")
	assert_eq(arts.unlocked_slots("hanzhou_sword", 180), [1, 2, 3, 4], "大成解鎖變招")
	assert_eq(arts.available_moves("hanzhou_sword", 0), ["hanzhou_sword.hanjiang_dianxue"], "初窺可用招式")
	assert_eq(arts.available_moves("basic_fist", 0).size(), 3, "基礎拳腳三招開局即可用")
	assert_eq(arts.available_moves("basic_fist", 180).size(), 4, "基礎拳腳大成解鎖變招")

func test_player_fighter_locks_moves() -> void:
	var f := player(40, ["hanzhou_sword.hanjiang_dianxue", "hanzhou_sword.guzhou_hengdu", "hanzhou_sword.yanhui_hanzhou"], 0)
	assert_eq(f["moves"], ["hanzhou_sword.hanjiang_dianxue"], "初窺只裝得上第 1 招")
	assert_eq(f["locked_moves"].size(), 2, "其餘招式鎖住")

func test_combat_xp_plus_three_per_use() -> void:
	var c = Combat.new(arts, make_rng())
	c.start(player(40, ["hanzhou_sword.hanjiang_dianxue", "basic_fist.chong_quan"]), dummy(10, 500),
		{"initiative_jitter": 0.0, "b_policy": fixed({"move": "foe.bandit_wrap"})})
	for i in 2:
		c.begin_round()
		c.resolve_round({"move": "hanzhou_sword.hanjiang_dianxue"})
	c.begin_round()
	c.resolve_round({"move": "basic_fist.chong_quan"})
	c.begin_round()
	c.resolve_round({"guard": true})
	c.begin_round()
	c.resolve_round({"yield": true})
	var r: Dictionary = c.get_result()
	assert_eq(r["xp_gains"].get("hanzhou_sword", 0), 6, "寒舟劍法用 2 次 +6")
	assert_eq(r["xp_gains"].get("basic_fist", 0), 3, "基礎拳腳用 1 次 +3")
	var found := false
	for e in r["effects"]:
		if e["key"] == "art.hanzhou_sword.xp":
			found = e["op"] == "add" and e["value"] == 6
	assert_true(found, "結果效果含 art.hanzhou_sword.xp +6")
