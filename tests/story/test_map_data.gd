## data/map.json 的結構檢查（對照 06_江湖地圖 與 ARCHITECTURE 的對手 id）。
extends "res://tests/test_case.gd"

const Expedition = preload("res://scripts/core/expedition.gd")

const ENEMY_IDS := ["sand_wolf", "horse_bandit", "bandit_chief", "water_bandit", "thug", "tomb_raider",
	"mystery_swordsman", "frontier_raider", "alliance_patrol", "black_market_thug", "mountain_bandit",
	"chiyan_disciple", "poison_bug", "alliance_disciple", "iron_guard", "mech_puppet", "treasure_hunter",
	"masked_man", "drunkard"]
const TERRAINS := ["desert", "river", "mountain_road", "town", "ruins", "canyon"]
const OPS := ["gte", "lte", "eq", "neq"]


func _cond_ok(c: Dictionary) -> bool:
	if not c.has("key"):
		return false
	for op in OPS:
		if c.has(op):
			return true
	return false


func _effect_ok(e: Dictionary) -> bool:
	return e.has("key") and e.has("value") and (e.get("op") == "add" or e.get("op") == "set")


func test_locations() -> void:
	var m := Expedition.load_map()
	var locs: Array = m["locations"]
	assert_eq(locs.size(), 13, "12 places + 鳴劍台")
	var free := locs.filter(func(l): return not l.get("story_only", false))
	assert_eq(free.size(), 12, "12 expedition places")
	var ids := {}
	for l in locs:
		assert_true(not ids.has(l["id"]), "unique id " + l["id"])
		ids[l["id"]] = true
		assert_true(l["risk"] >= 1 and l["risk"] <= 5, "risk " + l["id"])
		assert_true(l["tier"] in m["travel_cost"], "tier " + l["id"])
		assert_true(l["terrain"] in TERRAINS, "terrain " + l["id"])
		for en in l["enemies"]:
			assert_true(en in ENEMY_IDS, "enemy id %s at %s" % [en, l["id"]])
		var f: Dictionary = l["finale"]
		if f["type"] == "boss":
			assert_true(f["enemy_id"] in ENEMY_IDS, "boss id " + l["id"])
		for e in f.get("clear_effects", []):
			assert_true(_effect_ok(e), "clear effect " + l["id"])
		for alt in l["unlock_any"]:
			for c in alt:
				assert_true(_cond_ok(c), "unlock condition " + l["id"])
		if not l.get("story_only", false):
			assert_eq(l["event_slots"].size(), 4, "4 jianghu event slots " + l["id"])
			assert_true(l["encounter"] != "", "one 奇遇 " + l["id"])
	assert_true(locs.filter(func(l): return l.get("story_only", false))[0]["id"] == "mingjian_terrace", "鳴劍台 story only")

func test_tiers_by_ring() -> void:
	var expect := {1: "near", 2: "mid", 3: "far"}
	for l in Expedition.load_map()["locations"]:
		assert_eq(l["tier"], expect[int(l["ring"])], "tier follows ring " + l["id"])

func test_encounters() -> void:
	var m := Expedition.load_map()
	var encs: Array = m["encounters"]
	assert_eq(encs.size(), 15, "15 奇遇")
	var filled := encs.filter(func(e): return not e.has("todo"))
	assert_eq(filled.size(), 6, "6 written from the design table")
	var by_id := {}
	for e in encs:
		by_id[e["id"]] = e
		for c in e["conditions"]:
			assert_true(_cond_ok(c), "condition " + e["id"])
		for ef in e["effects"]:
			assert_true(_effect_ok(ef), "effect " + e["id"])
	for l in m["locations"]:
		if l["encounter"] != "":
			assert_true(by_id.has(l["encounter"]), "encounter exists " + l["encounter"])
			assert_true(l["id"] in by_id[l["encounter"]]["locations"], "encounter placed " + l["id"])
	assert_eq(by_id["sandstorm_night"]["season"], "summer", "沙暴夜 夏")
	assert_eq(by_id["tianji_endgame"]["requires_companion"], "wen_xiaolou", "天機殘局 溫小樓同行")

func test_companions() -> void:
	var comps: Array = Expedition.load_map()["companions"]
	var ids := comps.map(func(c): return c["id"])
	assert_eq(ids, ["pei_jiuniang", "bai_zhiqiu", "lei_zhenyue", "ye_tan", "lu_qingshan", "wen_xiaolou"], "six companions")
	for c in comps:
		assert_eq(c["favor_key"], "favor." + c["id"], "favor key " + c["id"])
		assert_true(c["assist"]["style"] in ["gang", "rou", "kuai", "heal", "none"], "assist style " + c["id"])

func test_story_months_point_to_locations() -> void:
	var m := Expedition.load_map()
	var ids: Array = m["locations"].map(func(l): return l["id"])
	assert_eq(m["story_months"].keys().size(), 8, "ch 9, 18–19, 31–35")
	for k in m["story_months"]:
		assert_true(m["story_months"][k]["location"] in ids, "story month location " + k)
