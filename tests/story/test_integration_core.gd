## 與核心模組 GameState 的整合冒煙測試。核心檔案不存在時略過（本模組不依賴它）。
extends "res://tests/test_case.gd"

const GS_PATH := "res://scripts/core/game_state.gd"
const Story = preload("res://scripts/core/story.gd")
const Expedition = preload("res://scripts/core/expedition.gd")


func _gs():
	if not ResourceLoader.exists(GS_PATH):
		return null
	return load(GS_PATH).new()


func test_ch06_with_real_game_state() -> void:
	var gs = _gs()
	if gs == null:
		return
	gs.apply_effects([{"op": "set", "key": "time.month", "value": 6}])
	var lei_before: float = float(gs.get_value("favor.lei_zhenyue"))
	var story = Story.new(gs)
	story.resolve_fight = func(_id, _ctx): return {"won": true, "effects": [{"op": "add", "key": "state.hp", "value": -20}]}
	assert_true(story.start_chapter(6), "start")
	for _i in 300:
		var step: Dictionary = story.next_step()
		if step["type"] == "choices":
			story.choose(0)
		elif step["type"] == "end":
			break
	assert_eq(story.bridge.errors, [], "no ink errors")
	assert_eq(gs.get_value("flag.ch06_choice"), 1, "choice flag")
	assert_eq(float(gs.get_value("favor.lei_zhenyue")), lei_before + 7.0, "出手 +5, win +2")
	assert_eq(gs.get_value("flag.seen_act1_ch06"), true, "seen")

func test_events_with_real_game_state() -> void:
	var gs = _gs()
	if gs == null:
		return
	var story = Story.new(gs)
	for id in story.events:
		var res: Dictionary = story.run_event_auto(id, func(c): return c.size() - 1)
		assert_true(res["completed"], id + " completes")
		assert_eq(story.bridge.errors, [], id + " no ink errors")

func test_expedition_with_real_game_state() -> void:
	var gs = _gs()
	if gs == null:
		return
	gs.apply_effects([{"op": "set", "key": "time.month", "value": 4}])
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var e = Expedition.new(Expedition.load_map(), gs, rng,
		func(_id, _ctx): return {"won": true, "effects": [{"op": "add", "key": "state.hp", "value": -5}]})
	assert_true(e.list_locations().size() == 13, "locations listed")
	assert_true(e.start("tujiu_fort"), "start")
	while not e.is_finished():
		e.choose_path(0)
	assert_eq(e.get_summary()["outcome"], "completed", "completed")
	assert_eq(gs.get_value("flag.cleared_tujiu_fort"), true, "cleared")
