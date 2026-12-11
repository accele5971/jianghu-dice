## 資料完整性：17 門武學、原型武學文案、ARCHITECTURE.md 的全部對手 id。
extends "res://tests/combat/combat_test_base.gd"

const CONTRACT_ENEMIES := ["sand_wolf", "horse_bandit", "bandit_chief", "water_bandit", "thug", "tomb_raider",
	"mystery_swordsman", "frontier_raider", "alliance_patrol", "black_market_thug", "mountain_bandit",
	"chiyan_disciple", "poison_bug", "alliance_disciple", "iron_guard", "mech_puppet", "treasure_hunter",
	"masked_man", "drunkard"]
const PROTOTYPE_ARTS := ["basic_fist", "hanzhou_sword", "liuyun_sword", "fengsha_blade", "chunshui_palm", "bixie_needle"]
const KEY_PREFIXES := ["attr.", "state.", "res.", "bond.", "favor.", "align.", "trait.", "inn.", "art.", "flag.", "time."]

func test_seventeen_arts() -> void:
	assert_eq(arts.art_ids().size(), 17, "初版 17 門武學")
	var move_arts := 0
	for id in arts.art_ids():
		var art: Dictionary = arts.get_art(id)
		for f in ["name", "type", "class", "weapon", "source", "requirements", "special", "special_note", "moves"]:
			assert_true(art.has(f), "%s 欄位 %s" % [id, f])
		if art["type"] == "move":
			move_arts += 1
			assert_eq(art["moves"].size(), 4, id + " 3 招 + 變招")
		for c in art["requirements"]:
			var ok := false
			for p in KEY_PREFIXES:
				if str(c["key"]).begins_with(p):
					ok = true
			assert_true(ok, "%s 條件鍵 %s 符合共用狀態鍵" % [id, c["key"]])
	assert_eq(move_arts, 10, "招式類武學 10 門")

func test_prototype_texts_complete() -> void:
	for id in PROTOTYPE_ARTS:
		for m in arts.get_art(id)["moves"]:
			assert_true(not m.get("todo", false), "%s.%s 非待辦" % [id, m["id"]])
			for k in ["clear", "vague", "counter", "countered", "same"]:
				var t := str(m.get("text", {}).get(k, ""))
				assert_true(t.length() >= 6, "%s.%s 文案 %s" % [id, m["id"], k])

func test_design_example_move() -> void:
	var m: Dictionary = arts.get_move("hanzhou_sword.hanjiang_dianxue")
	assert_eq(m["name"], "寒江點雪", "名稱")
	assert_eq(m["class"], "kuai", "快")
	assert_eq(int(m["power"]), 20, "威力 20")
	assert_eq(int(m["cost"]), 8, "內力 8")
	assert_almost(float(m["effect"]["initiative_down"]), 0.2, 0.0001, "先手 -20%")
	assert_eq(arts.get_art("hanzhou_sword")["weapon"], "sword", "劍")

func test_learn_requirements() -> void:
	assert_true(arts.can_learn("hanzhou_sword", {"bond.master": 60, "attr.agility": 40}), "託付 + 身法 40")
	assert_true(not arts.can_learn("hanzhou_sword", {"bond.master": 59, "attr.agility": 40}), "情誼不足")
	assert_true(arts.can_learn("basic_fist", {}), "基礎拳腳無條件")
	assert_true(arts.can_learn("tianji_sword", {"flag.half_formula": true}), "旗標條件")
	assert_true(not arts.can_learn("tianji_sword", {}), "缺旗標")

func test_all_contract_enemies_present() -> void:
	for id in CONTRACT_ENEMIES:
		var f: Dictionary = arts.make_enemy_fighter(id)
		assert_true(not f.is_empty(), "對手 " + id)
		if f.is_empty():
			continue
		var classes := {}
		for mid in f["moves"]:
			var m: Dictionary = arts.get_move(mid)
			assert_true(not m.is_empty(), "%s 招式 %s 存在" % [id, mid])
			classes[m.get("class", "")] = true
			assert_true(str(m.get("text", {}).get("clear", "")) != "", "%s 招式 %s 起勢（清楚）" % [id, mid])
			assert_true(str(m.get("text", {}).get("vague", "")) != "", "%s 招式 %s 起勢（模糊）" % [id, mid])
		assert_true(classes.has("gang") and classes.has("rou") and classes.has("kuai"), id + " 招式池涵蓋剛柔快")

func test_faction_preferences() -> void:
	assert_eq(arts.get_enemy("alliance_patrol")["prefer"], "gang", "武林盟偏剛")
	assert_eq(arts.get_enemy("chiyan_disciple")["prefer"], "kuai", "赤焰宮偏快")
	assert_eq(arts.enemy_data["factions"]["liushan"]["prefer"], "rou", "六扇門偏柔")
	assert_eq(arts.get_enemy("sand_wolf")["prefer"], "kuai", "沙狼（快）")
	assert_eq(arts.get_enemy("water_bandit")["prefer"], "rou", "水賊（柔）")
	assert_eq(arts.get_enemy("mech_puppet")["prefer"], "rou", "機關傀儡（柔）")
	assert_eq(arts.get_enemy("treasure_hunter")["prefer"], "", "尋寶江湖人三類皆有")

func test_risk_scaling() -> void:
	var r1: Dictionary = arts.make_enemy_fighter("horse_bandit")
	var r2: Dictionary = arts.make_enemy_fighter("horse_bandit", 2)
	assert_eq(r1["risk"], 1, "預設險惡度")
	assert_true(r2["attrs"]["attr.constitution"] > r1["attrs"]["attr.constitution"], "險惡度 2 較強")
	assert_eq(arts.recommended_attr(5), 70.0, "險惡 5 建議資質 70")
	var r6: Dictionary = arts.make_enemy_fighter("iron_guard", 6)
	assert_eq(r6["risk"], 5, "冬季險惡 6 取上限 5")
