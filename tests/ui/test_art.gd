## 美術整合：每個畫面在「素材齊全」與「素材全缺」兩種情況下都能建立；cut-in 觸發規則；晝夜規則；設定檔。
## 「素材齊全」用測試自己產生的假圖（user://test_art，檔名照 art_contract），不依賴其他美術的交件進度。
extends "res://tests/test_case.gd"

const GameSession = preload("res://scripts/game/game_session.gd")
const Art = preload("res://scripts/ui/art.gd")
const CutinRules = preload("res://scripts/ui/cutin_rules.gd")
const Settings = preload("res://scripts/ui/settings.gd")
const HubScreen = preload("res://scripts/ui/screens/hub.gd")
const DialogueScene = preload("res://scenes/ui/dialogue_box.tscn")

const FAKE := "user://test_art"


class FakeMain:
	extends RefCounted
	var session


class FakeCombat:
	extends RefCounted
	var a := {"id": "player", "name": "燕歸", "art_xp": {}, "moves": []}
	var b := {"id": "bandit_chief", "name": "寨主", "boss": true, "moves": [], "prefer": "kuai"}
	var boss_shifted := false
	var over := false
	var result := {}

	func fighter(s: String) -> Dictionary:
		return a if s == "a" else b

	func is_over() -> bool:
		return over

	func get_result() -> Dictionary:
		return result


func _main():
	var m = FakeMain.new()
	m.session = GameSession.new()
	m.session.new_game("", 4)
	return m


func _build(name: String, m, args: Dictionary = {}) -> Control:
	var s: Control = load("res://scenes/screens/%s.tscn" % name).instantiate()
	Engine.get_main_loop().root.add_child(s)
	s.setup(m, args)
	return s


## 依 art_contract 檔名產生最小的假素材（單色、只用調色盤色）。
func _make_fake_art() -> void:
	var dirs := ["bg", "cg", "fx", "portraits", "sprites", "cutin", "ui"]
	for d in dirs:
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(FAKE.path_join(d)))
	var paper := Color("e9dcbf")
	var ink := Color("1c1b22")
	var files := {
		"bg/inn_exterior_winter_day.png": Vector2i(180, 140), "bg/inn_exterior_winter_night.png": Vector2i(180, 140),
		"bg/inn_interior_day.png": Vector2i(180, 140), "bg/inn_interior_night.png": Vector2i(180, 140),
		"bg/title.png": Vector2i(180, 320), "bg/duel_inn.png": Vector2i(180, 100), "bg/duel_desert.png": Vector2i(180, 100),
		"bg/loc_huangsha_ridge.png": Vector2i(180, 140), "cg/act1_ch06.png": Vector2i(180, 140),
		"fx/snow_0.png": Vector2i(180, 140), "fx/snow_1.png": Vector2i(180, 140),
		"portraits/lei_zhenyue_calm.png": Vector2i(64, 96), "portraits/yan_gui_m_calm.png": Vector2i(64, 96),
		"sprites/disciple_m.png": Vector2i(128, 320), "sprites/drunkard.png": Vector2i(128, 320),
		"sprites/horse_bandit.png": Vector2i(128, 320), "cutin/disciple_m.png": Vector2i(120, 48),
	}
	for f in files:
		var sz: Vector2i = files[f]
		var img := Image.create(sz.x, sz.y, false, Image.FORMAT_RGBA8)
		img.fill(paper)
		img.fill_rect(Rect2i(0, 0, sz.x, 2), ink)
		img.save_png(ProjectSettings.globalize_path(FAKE.path_join(f)))
	# 介面元件沿用真正的 assets/ui
	var src := DirAccess.open("res://assets/ui")
	if src != null:
		for f in src.get_files():
			if f.ends_with(".png") or f.ends_with(".json"):
				var bytes := FileAccess.get_file_as_bytes("res://assets/ui/" + f)
				if bytes.is_empty():
					continue
				var out := FileAccess.open(FAKE.path_join("ui/" + f), FileAccess.WRITE)
				out.store_buffer(bytes)
				out.close()


## 建立所有畫面（含各模式）與文字框；回傳建立過的節點數。
func _build_everything(label: String) -> Dictionary:
	var m = _main()
	var out := {}
	var cases := [
		["title", {"has_save": true}], ["hub", {}], ["hub", {"night": true}], ["schedule", {}],
		["map", {"mode": "view"}], ["map", {"mode": "expedition"}], ["inn", {}], ["inn", {"ledger": true, "settlement": {}}],
		["stats", {}], ["exam", {"quarter": {"personality": {"trait_points": {"calm": 6}, "dominant": ["calm"], "locked": false}}, "quarter_no": 1}],
	]
	for c in cases:
		var s := _build(c[0], m, c[1])
		assert_true(s.get_child_count() > 0, "%s: %s builds" % [label, c[0]])
		if c[0] == "hub":
			out["hub_art"] = s.scene.has_art()
		if c[0] == "title":
			out["title_art"] = s.has_title_art
		s.free()
	# 闖蕩路段
	var exp = m.session.expedition
	if exp.start("huangsha_ridge", ""):
		var s := _build("map", m, {"mode": "path", "options": exp.get_options(), "segment": 0, "silver": 0})
		assert_true(s.get_child_count() > 0, label + ": path builds")
		s.free()
	# 過招
	var c = m.session.create_duel("horse_bandit", {})
	var d := _build("duel", m, {"combat": c, "terrain": "inn", "enemy_id": "horse_bandit"})
	out["duel_bg"] = d._scene.has_bg_art()
	out["duel_sprites"] = d._scene.has_sprite("a") and d._scene.has_sprite("b")
	d._act({"move": d.view["moves"][0]["id"]})
	assert_true(d.phase in ["result", "over"], label + ": duel resolves with presentation")
	d.preview_cutin()
	assert_true(d._cutin.playing, label + ": cut-in poses")
	d.free()
	# 文字框：立繪、名牌、CG
	var box: Control = DialogueScene.instantiate()
	Engine.get_main_loop().root.add_child(box)
	box.open("第 6 章")
	box.set_cg(Art.tex("cg/act1_ch06.png"))
	box.show_screen("雷震岳", ["「掌櫃的！」"], "", "lei_zhenyue", "angry")
	out["portrait"] = box._portrait.visible
	out["cg"] = box.has_cg()
	assert_true(box._name_plate.visible, label + ": name plate visible")
	box.show_choices(["出手", "報信"])
	assert_eq(box.selected_choice(), 0, label + ": first choice highlighted")
	box.free()
	return out


func test_screens_build_without_art() -> void:
	Art.set_base("")
	var r := _build_everything("no art")
	assert_eq(r.get("hub_art"), false, "hub falls back to placeholder")
	assert_eq(r.get("title_art"), false, "title falls back")
	assert_eq(r.get("duel_bg"), false, "duel bg placeholder")
	assert_eq(r.get("duel_sprites"), false, "duel figure placeholder")
	assert_eq(r.get("portrait"), false, "no portrait")
	assert_eq(r.get("cg"), false, "no cg")
	Art.set_base(Art.DEFAULT_BASE)


func test_screens_build_with_art() -> void:
	_make_fake_art()
	Art.set_base(FAKE)
	var r := _build_everything("fake art")
	assert_eq(r.get("hub_art"), true, "hub uses inn_exterior art")
	assert_eq(r.get("title_art"), true, "title uses title.png")
	assert_eq(r.get("duel_bg"), true, "duel uses duel_inn")
	assert_eq(r.get("duel_sprites"), true, "duel uses sprite sheets")
	assert_eq(r.get("portrait"), true, "portrait falls back from angry to calm")
	assert_eq(r.get("cg"), true, "chapter cg shown")
	var sh = Art.sheet("disciple_m")
	assert_eq(sh.cell, 32, "cell inferred from sheet height / 10")
	assert_eq(sh.attack("right", 2).region, Rect2(64, 192, 32, 32), "attack right frame 2 region")
	assert_eq(sh.hurt("left").region, Rect2(32, 256, 32, 32), "hurt left region")
	assert_eq(Art.frames("fx/snow").size(), 2, "fx frames")
	Art.set_base(Art.DEFAULT_BASE)


func test_hub_day_night_rule() -> void:
	assert_eq(HubScreen.is_night(1), false, "week 1 day")
	assert_eq(HubScreen.is_night(3), false, "week 3 day")
	assert_eq(HubScreen.is_night(4), true, "week 4 night")
	assert_eq(HubScreen.is_night(2, true), true, "playing the week = night")


func test_cutin_variant_and_yuanman() -> void:
	var m = _main()
	var arts = m.session.arts
	var fc := FakeCombat.new()
	fc.a["art_xp"] = {"basic_fist": 400.0}  # 圓滿
	var summary := {"first": "a", "actions": {"a": {"move": "basic_fist.lianhuan_sanji"}, "b": {"guard": true}},
		"classes": {"a": "gang", "b": ""}, "relation": "neutral", "damage": {"a": 5, "b": 0}}
	var seen: Array = []
	var plan := CutinRules.decide(fc, arts, {"move": "basic_fist.lianhuan_sanji"}, summary, false, seen, "first", 0)
	assert_eq(plan["pre"].size(), 1, "variant at yuanman -> one full cut-in")
	assert_eq(plan["pre"][0]["kind"], "yuanman", "yuanman wins over plain variant")
	assert_true(plan["pre"][0]["yuanman"], "yuanman seal")
	assert_almost(plan["pre"][0]["sec"], 1.2, 0.001, "yuanman is 1.2 s")
	assert_eq(seen, ["basic_fist"], "yuanman recorded")
	# 第二次：只剩變招；每場首次模式下已播過一次 -> 不播
	plan = CutinRules.decide(fc, arts, {}, summary, false, seen, "first", 1)
	assert_eq(plan["pre"].size(), 0, "first-per-fight suppresses second")
	plan = CutinRules.decide(fc, arts, {}, summary, false, seen, "all", 1)
	assert_eq(plan["pre"].size(), 1, "all mode plays again")
	assert_eq(plan["pre"][0]["kind"], "variant", "plain variant after yuanman seen")
	plan = CutinRules.decide(fc, arts, {}, summary, false, seen, "off", 0)
	assert_eq(plan["pre"].size(), 0, "off mode")
	# 一般招式不觸發
	summary["actions"]["a"] = {"move": "basic_fist.chong_quan"}
	fc.a["art_xp"] = {"basic_fist": 10.0}
	plan = CutinRules.decide(fc, arts, {}, summary, false, [], "all", 0)
	assert_eq(plan["pre"].size(), 0, "normal move no cut-in")


func test_cutin_boss_and_short_effects() -> void:
	var m = _main()
	var arts = m.session.arts
	var fc := FakeCombat.new()
	fc.b["moves"] = arts.get_enemy("bandit_chief").get("moves", [])
	var sig := CutinRules.signature_move(fc.b, arts)
	assert_true(sig != "", "boss has a signature move")
	var summary := {"first": "b", "actions": {"a": {"guard": true}, "b": {"move": sig}},
		"classes": {"a": "", "b": "gang"}, "relation": "neutral", "damage": {"a": 0, "b": 8}}
	var plan := CutinRules.decide(fc, arts, {"guard": true}, summary, false, [], "all", 0)
	assert_eq(plan["pre"].size(), 1, "boss signature cut-in")
	assert_eq(plan["pre"][0]["side"], "b", "opponent version (flipped)")
	# 非頭目不觸發
	fc.b["boss"] = false
	assert_eq(CutinRules.signature_move(fc.b, arts), "", "non-boss has no signature")
	fc.b["boss"] = true
	# 換招：boss_shifted 由 false 變 true
	fc.boss_shifted = true
	summary["actions"]["b"] = {"guard": true}
	plan = CutinRules.decide(fc, arts, {}, summary, false, [], "all", 0)
	assert_eq(plan["post"].size(), 1, "boss shift cut-in after the round")
	plan = CutinRules.decide(fc, arts, {}, summary, true, [], "all", 0)
	assert_eq(plan["post"].size(), 0, "shift plays once")
	# 克制短演出與決勝
	summary["relation"] = "counter"
	fc.over = true
	fc.result = {"winner": "a", "outcome": "ko"}
	plan = CutinRules.decide(fc, arts, {}, summary, true, [], "off", 0)
	var types: Array = []
	for e in plan["short"]:
		types.append(e["type"])
	assert_eq(types, ["counter", "finish"], "counter flash + finishing freeze even when cut-ins are off")
	fc.result = {"winner": "a", "outcome": "spared"}
	plan = CutinRules.decide(fc, arts, {}, summary, true, [], "off", 0)
	assert_eq(plan["short"].back()["outcome"], "spared", "spare gets the finish effect")
	fc.result = {"winner": "b", "outcome": "yield"}
	plan = CutinRules.decide(fc, arts, {}, summary, true, [], "off", 0)
	assert_eq(plan["short"].size(), 1, "yield has no finish effect")


func test_cutin_setting_persists() -> void:
	var old := Settings.path
	var p := "user://test_settings.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
	Settings.use_file(p)
	assert_eq(Settings.cutin_mode(), "first", "default first-per-fight")
	assert_eq(Settings.next_cutin_mode(), "all", "cycle -> all")
	Settings.use_file(p)
	assert_eq(Settings.cutin_mode(), "all", "saved to file")
	Settings.set_cutin_mode("off")
	assert_eq(Settings.cutin_mode(), "off", "off")
	Settings.use_file(old)


func test_yuanman_seen_saved() -> void:
	var m = _main()
	m.session.cutin_yuanman_seen = ["basic_fist"]
	var d: Dictionary = m.session.to_dict()
	var s2 = GameSession.new()
	s2.from_dict(JSON.parse_string(JSON.stringify(d)))
	assert_eq(s2.cutin_yuanman_seen, ["basic_fist"], "round trip")
