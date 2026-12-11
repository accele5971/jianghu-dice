extends "res://tests/test_case.gd"

const InkBridge = preload("res://scripts/core/ink_bridge.gd")
const FakeState = preload("res://tests/story/fake_state.gd")
const FIXTURE := "res://tests/story/fixtures/bridge_test.json"


func _bridge(state = null):
	var b = InkBridge.new()
	assert_true(b.load_story_file(FIXTURE), "fixture loads")
	if state != null:
		b.attach_state(state)
	return b


func _all_text(screens: Array) -> String:
	var t := ""
	for s in screens:
		t += "\n".join(s["lines"]) + "\n"
	return t


func _pick_text(text: String) -> Callable:
	return func(choices: Array) -> int:
		for c in choices:
			if c["text"] == text:
				return c["index"]
		return -1


# --- 標籤解析 -------------------------------------------------------------- #

func test_parse_fx_add_int() -> void:
	assert_eq(InkBridge.parse_fx_tag("fx:add attr.charm 1"), {"op": "add", "key": "attr.charm", "value": 1}, "add int")

func test_parse_fx_negative_and_float() -> void:
	assert_eq(InkBridge.parse_fx_tag(" fx:add res.silver -5 "), {"op": "add", "key": "res.silver", "value": -5}, "negative")
	assert_eq(InkBridge.parse_fx_tag("fx:add attr.charm 0.5"), {"op": "add", "key": "attr.charm", "value": 0.5}, "float")

func test_parse_fx_set_bool_int_string() -> void:
	assert_eq(InkBridge.parse_fx_tag("fx:set flag.saw_broken_sword true"), {"op": "set", "key": "flag.saw_broken_sword", "value": true}, "bool")
	assert_eq(InkBridge.parse_fx_tag("fx:set flag.ch06_choice 2"), {"op": "set", "key": "flag.ch06_choice", "value": 2}, "int")
	assert_eq(InkBridge.parse_fx_tag("fx:set flag.mode \"x\"")["value"], "x", "quoted string")

func test_parse_fx_errors() -> void:
	assert_true(InkBridge.parse_fx_tag("fx:add attr.charm").has("error"), "missing value")
	assert_true(InkBridge.parse_fx_tag("fx:mul attr.charm 2").has("error"), "bad op")
	assert_true(InkBridge.parse_fx_tag("fx:add attr.charm lots").has("error"), "add non-number")
	assert_eq(InkBridge.parse_fx_tag("speaker:lei_zhenyue"), {}, "non-fx tag")

func test_parse_tags_mixed() -> void:
	var p := InkBridge.parse_tags(["fx:add attr.courage 3", "fight:horse_bandit", "speaker:master", "break", "chapter:6"])
	assert_eq(p["effects"].size(), 1, "one effect")
	assert_eq(p["fight"], "horse_bandit", "fight")
	assert_eq(p["speaker"], "master", "speaker")
	assert_true(p["break"], "break")
	assert_eq(p["other"], ["chapter:6"], "other tags kept")
	assert_eq(InkBridge.parse_tags(null)["effects"], [], "null tags")

func test_key_var_mapping() -> void:
	assert_eq(InkBridge.key_to_var("attr.agility"), "attr__agility", "key->var")
	assert_eq(InkBridge.var_to_key("art__liuyun_sword__xp"), "art.liuyun_sword.xp", "var->key keeps single underscores")
	assert_eq(InkBridge.to_ink_value(40.0), 40, "integral float -> int")
	assert_eq(InkBridge.to_ink_value(40.5), 40.5, "fraction kept")


# --- 畫面切分 -------------------------------------------------------------- #

func test_split_long_text_at_punctuation() -> void:
	var text := "一二三四五六七八九十。".repeat(7) # 77 字
	var chunks := InkBridge.split_long_text(text, 60)
	assert_eq(chunks.size(), 2, "two chunks")
	assert_eq(chunks[0].length(), 55, "cut after a full stop")
	assert_eq("".join(chunks), text, "nothing lost")

func test_split_long_text_hard_cut() -> void:
	var chunks := InkBridge.split_long_text("字".repeat(130), 60)
	assert_eq(chunks.size(), 3, "hard cut")
	for c in chunks:
		assert_true(c.length() <= 60, "chunk <= 60")

func test_screen_budget() -> void:
	var lines := []
	for t in ["一".repeat(40), "短。", "又一行。", "第四。"]:
		lines.append({"text": t, "speaker": "", "effects": []})
	var screens := InkBridge.split_screens(lines, 3, 20)
	assert_eq(screens.size(), 2, "40 chars = 2 lines, +1 line, then new screen")
	assert_eq(screens[0]["lines"].size(), 2, "first screen")
	for s in screens:
		var used := 0
		for l in s["lines"]:
			used += InkBridge.display_lines(l, 20)
		assert_true(used <= 3, "<=3 display lines")


# --- 執行小故事 ------------------------------------------------------------ #

func test_sync_state_and_gated_choice() -> void:
	var st := FakeState.new({"attr.agility": 40.0})
	var b = _bridge(st)
	assert_true(b.start("gate_test", {"disciple_name": "小燕"}), "start")
	var s1: Dictionary = b.next_step()
	assert_eq(s1["type"], "screen", "first step is a screen")
	assert_true(s1["lines"][0].contains("小燕的身法是 40"), "synced var and extra var: " + str(s1["lines"]))
	var step: Dictionary = s1
	while step["type"] == "screen":
		step = b.next_step()
	assert_eq(step["type"], "choices", "choices")
	var texts := []
	for c in step["choices"]:
		texts.append(c["text"])
	assert_eq(texts, ["出手", "輕身上屋", "離開"], "agility 40 unlocks gated choice")

func test_gated_choice_hidden_when_low() -> void:
	var b = _bridge(FakeState.new({"attr.agility": 10}))
	b.start("gate_test")
	var step: Dictionary = b.next_step()
	while step["type"] == "screen":
		step = b.next_step()
	assert_eq(step["choices"].size(), 2, "gated choice hidden")

func test_fx_tags_applied_and_resynced() -> void:
	var st := FakeState.new({"attr.courage": 5, "res.silver": 100})
	var b = _bridge(st)
	b.start("gate_test")
	var out: Dictionary = b.run_auto(_pick_text("離開"))
	assert_true(out["ended"], "ended")
	assert_eq(st.get_value("attr.courage"), 8, "courage +3 applied to state")
	assert_eq(st.get_value("flag.met"), true, "flag set")
	assert_true(_all_text(out["screens"]).contains("膽識現在是 8"), "ink sees updated value in the same knot")
	assert_eq(out["effects"].size(), 2, "end step lists effects")
	assert_eq(b.errors, [], "no errors")

func test_fight_request_win() -> void:
	var st := FakeState.new({"res.silver": 100, "state.hp": 100})
	var b = _bridge(st)
	b.start("gate_test")
	var seen := []
	var resolver := func(enemy_id: String, ctx: Dictionary) -> Dictionary:
		seen.append([enemy_id, ctx["knot"]])
		return {"won": true, "effects": [{"op": "add", "key": "state.hp", "value": -30}]}
	var out: Dictionary = b.run_auto(_pick_text("出手"), resolver)
	assert_eq(seen, [["horse_bandit", "gate_test"]], "fight requested once with context")
	assert_true(_all_text(out["screens"]).contains("你贏了"), "fight_won read by ink")
	assert_eq(st.get_value("state.hp"), 70, "fight effects applied")
	assert_eq(st.get_value("res.silver"), 105, "-5 then +10 from win branch")

func test_fight_request_loss_and_manual_api() -> void:
	var st := FakeState.new({"res.silver": 100})
	var b = _bridge(st)
	b.start("gate_test")
	var step: Dictionary = b.next_step()
	while step["type"] != "choices":
		step = b.next_step()
	b.choose(0)
	step = b.next_step()
	while step["type"] == "screen":
		step = b.next_step()
	assert_eq(step["type"], "fight", "fight step")
	assert_eq(b.next_step()["type"], "fight", "fight repeats until resolved")
	assert_true(b.submit_fight_result({"won": false, "effects": []}), "submit")
	var text := ""
	step = b.next_step()
	while step["type"] == "screen":
		text += "".join(step["lines"])
		step = b.next_step()
	assert_true(text.contains("你輸了"), "loss branch")
	assert_eq(step["type"], "end", "ends")
	assert_eq(st.get_value("res.silver"), 95, "no win reward")

func test_screens_from_story() -> void:
	var b = _bridge()
	b.start("screens_test")
	var out: Dictionary = b.run_auto(func(_c): return 0)
	var screens: Array = out["screens"]
	assert_eq(screens.size(), 5, "screens: " + str(screens))
	assert_eq(screens[0]["lines"].size(), 3, "three short lines fill the first screen")
	assert_eq(screens[2]["speaker"], "lei_zhenyue", "speaker screen")
	assert_eq(screens[2]["lines"].size(), 2, "same speaker grouped")
	assert_eq(screens[4]["lines"], ["強制換畫面。"], "break tag forces a new screen")

func test_bad_tag_reported() -> void:
	var b = _bridge()
	b.start("bad_tag_test")
	b.run_auto(func(_c): return 0)
	assert_eq(b.errors.size(), 1, "bad fx tag reported")

func test_unknown_knot() -> void:
	var b = _bridge()
	assert_true(not b.start("no_such_knot"), "unknown knot refused")
	assert_eq(b.next_step()["type"], "end", "nothing to run")

func test_without_state_mirrors_effects_into_ink() -> void:
	var b = _bridge()
	b.start("gate_test")
	var out: Dictionary = b.run_auto(_pick_text("離開"))
	assert_true(_all_text(out["screens"]).contains("膽識現在是 3"), "stateless run still updates ink var")
