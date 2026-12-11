## 劇情內容測試：data/events.json 與 ink/build/main.json 的四則範例事件、第 6 章。
## 選項文字、條件與結果逐一對照 docs/design/04_養成系統.md、05_客棧經營.md 的事件範例表。
extends "res://tests/test_case.gd"

const Story = preload("res://scripts/core/story.gd")
const InkBridge = preload("res://scripts/core/ink_bridge.gd")
const FakeState = preload("res://tests/story/fake_state.gd")

const BASE := {
	"time.month": 2, "time.week": 1,
	"attr.constitution": 15, "attr.inner_power": 15, "attr.agility": 15,
	"attr.insight": 20, "attr.courage": 10, "attr.charm": 15,
	"state.hp": 100, "state.mood": 50, "res.silver": 100, "bond.master": 10,
	"favor.ye_tan": 10, "favor.lu_qingshan": 10, "favor.pei_jiuniang": 0, "favor.lei_zhenyue": 0,
	"align.chivalry": 0, "align.evil": 0, "inn.fame": 5,
}


func _state(overrides: Dictionary = {}, core_defaults := false):
	var v := BASE.duplicate()
	v.merge(overrides, true)
	return FakeState.new(v, core_defaults)


## 跑一則事件：第一次出現選項時挑 pick_text，回傳 [state, 第一組選項文字, run_auto 結果]。
func _run(event_id: String, pick_text: String, overrides: Dictionary = {}) -> Array:
	var st = _state(overrides)
	var story = Story.new(st)
	assert_eq(story.errors, [], "story loads")
	var offered := []
	var picker := func(choices: Array) -> int:
		if offered.is_empty():
			for c in choices:
				offered.append(c["text"])
		for c in choices:
			if c["text"] == pick_text:
				return c["index"]
		return 0
	var res: Dictionary = story.run_event_auto(event_id, picker)
	assert_true(res["completed"], event_id + " completes")
	assert_eq(story.bridge.errors, [], event_id + " no ink errors")
	return [st, offered, res]


func _delta(st, key: String) -> float:
	return st.num(key) - float(BASE.get(key, 0))


# --- events.json ---------------------------------------------------------- #

func test_events_json_records_valid() -> void:
	var story = Story.new(null)
	assert_eq(story.errors, [], "loads")
	var cats := ["main", "festival", "crisis", "bond", "daily", "jianghu", "encounter", "exam"]
	var acts := ["train_attr", "train_art", "master_guidance", "study", "meditate", "chores", "socialize", "rest", "cook", "spar", "herbalism"]
	assert_eq(story.events.size(), 5, "five records")
	for rec in story.events.values():
		assert_true(rec["category"] in cats, "category " + rec["id"])
		if rec.has("activity"):
			assert_true(rec["activity"] in acts, "activity " + rec["id"])
		assert_true(story.bridge.has_knot(rec["ink_knot"]), "knot exists " + rec["ink_knot"])
		assert_true(rec.has("once") and rec.has("weight"), "once/weight " + rec["id"])
		for c in rec["conditions"]:
			assert_true(c.has("key") and (c.has("gte") or c.has("lte") or c.has("eq") or c.has("neq")), "condition format " + rec["id"])

func test_event_conditions_and_once() -> void:
	var st = _state({"time.month": 3, "attr.agility": 25})
	var story = Story.new(st)
	assert_true(story.is_event_available("bond_ye_tan_1"), "winter year 1, agility 25")
	st.values["attr.agility"] = 24
	assert_true(not story.is_event_available("bond_ye_tan_1"), "agility 24")
	st.values["attr.agility"] = 30
	st.values["time.month"] = 4
	assert_true(not story.is_event_available("bond_ye_tan_1"), "spring is too late")
	assert_true(story.is_event_available("daily_drunkard"), "drunkard has no extra condition")
	story.run_event_auto("daily_drunkard", func(_c): return 0)
	assert_true(not story.is_event_available("daily_drunkard"), "once: seen flag set")
	assert_true(not story.is_event_available("crisis_runaway"), "needs 2 low-mood weeks")
	st.values["state.low_mood_weeks"] = 2
	assert_true(story.is_event_available("crisis_runaway"), "runaway available")

func test_chapter_knot_naming() -> void:
	assert_eq(Story.chapter_knot(1), "act1_ch01", "ch1")
	assert_eq(Story.chapter_knot(6), "act1_ch06", "ch6")
	assert_eq(Story.chapter_knot(13), "act2_ch13", "ch13")
	assert_eq(Story.chapter_knot(36), "act3_ch36", "ch36")


# --- 醉漢鬧事 -------------------------------------------------------------- #

func test_drunkard_options_text() -> void:
	var r := _run("daily_drunkard", "", {"attr.charm": 20})
	assert_eq(r[1], ["出手把人架出去", "好言相勸，端上一碗醒酒湯", "在他酒裡多摻一瓢水，照價收錢"], "option texts")
	r = _run("daily_drunkard", "", {"attr.charm": 19})
	assert_eq(r[1].size(), 2, "charm 19 hides the soup option")

func test_drunkard_throw_out_success() -> void:
	var st = _run("daily_drunkard", "出手把人架出去", {"attr.constitution": 25})[0]
	assert_eq(_delta(st, "attr.courage"), 3.0, "courage +3")
	assert_eq(st.num("trait.steadfast"), 2.0, "steadfast +2")
	assert_eq(_delta(st, "state.hp"), 0.0, "no hp loss")

func test_drunkard_throw_out_failure() -> void:
	var st = _run("daily_drunkard", "出手把人架出去", {"attr.constitution": 24})[0]
	assert_eq(_delta(st, "state.hp"), -15.0, "hp -15")
	assert_eq(_delta(st, "state.mood"), -5.0, "mood -5")
	assert_eq(_delta(st, "attr.courage"), 0.0, "no courage")

func test_drunkard_soup() -> void:
	var st = _run("daily_drunkard", "好言相勸，端上一碗醒酒湯", {"attr.charm": 20})[0]
	assert_eq(st.num("attr.charm"), 21.0, "charm +1")
	assert_eq(st.num("trait.calm"), 2.0, "calm +2")
	assert_eq(_delta(st, "res.silver"), -5.0, "silver -5")
	assert_eq(st.get_value("flag.drunkard_regular"), true, "becomes a regular")

func test_drunkard_water_down() -> void:
	var st = _run("daily_drunkard", "在他酒裡多摻一瓢水，照價收錢")[0]
	assert_eq(_delta(st, "res.silver"), 20.0, "silver +20")
	assert_eq(st.num("trait.cunning"), 3.0, "cunning +3")
	assert_eq(_delta(st, "align.evil"), 1.0, "evil +1")


# --- 夜曇第 1 段 ------------------------------------------------------------ #

func test_ye_tan_options_text() -> void:
	var r := _run("bond_ye_tan_1", "", {"attr.agility": 30})
	assert_eq(r[1], ["大喊抓賊", "悄悄跟上屋頂", "假裝沒看見，回去告訴師父"], "option texts")
	r = _run("bond_ye_tan_1", "", {"attr.agility": 29})
	assert_eq(r[1].size(), 2, "agility 29 hides the rooftop option")

func test_ye_tan_shout() -> void:
	var st = _run("bond_ye_tan_1", "大喊抓賊")[0]
	assert_eq(_delta(st, "favor.ye_tan"), -5.0, "ye_tan -5")
	assert_eq(_delta(st, "align.chivalry"), 2.0, "chivalry +2")
	assert_eq(st.get_value("flag.lu_qingshan_visit_pending"), true, "Lu visits next week")

func test_ye_tan_follow() -> void:
	var st = _run("bond_ye_tan_1", "悄悄跟上屋頂", {"attr.agility": 30})[0]
	assert_eq(_delta(st, "favor.ye_tan"), 5.0, "ye_tan +5")
	assert_eq(_delta(st, "attr.courage"), 2.0, "courage +2")
	assert_eq(st.get_value("flag.knows_jade_search"), true, "main-story flag")

func test_ye_tan_tell_master() -> void:
	var st = _run("bond_ye_tan_1", "假裝沒看見，回去告訴師父", {"time.month": 2})[0]
	assert_eq(_delta(st, "bond.master"), 3.0, "bond +3")
	assert_eq(st.num("trait.calm"), 1.0, "calm +1")
	assert_eq(st.get_value("flag.ye_tan_bond2_after_month"), 5, "segment 2 delayed one season")


# --- 離家出走 -------------------------------------------------------------- #

func test_runaway_options_text() -> void:
	var r := _run("crisis_runaway", "", {"favor.pei_jiuniang": 20})
	assert_eq(r[1], ["立刻出門去找", "請裴九娘幫忙打聽", "等他自己回來"], "option texts")
	r = _run("crisis_runaway", "", {"favor.pei_jiuniang": 19})
	assert_eq(r[1].size(), 2, "pei favor 19 hides option")

func test_runaway_search() -> void:
	var st = _run("crisis_runaway", "立刻出門去找")[0]
	assert_eq(st.get_value("flag.cancel_slots_next_week"), 4, "all slots next week")
	assert_eq(_delta(st, "bond.master"), 10.0, "bond +10")
	assert_eq(_delta(st, "state.mood"), 20.0, "mood +20")

func test_runaway_ask_pei() -> void:
	var st = _run("crisis_runaway", "請裴九娘幫忙打聽", {"favor.pei_jiuniang": 20})[0]
	assert_eq(st.get_value("flag.cancel_slots_next_week"), 2, "2 slots")
	assert_eq(_delta(st, "bond.master"), 5.0, "bond +5")
	assert_eq(st.num("favor.pei_jiuniang"), 23.0, "pei +3")
	assert_eq(_delta(st, "state.mood"), 15.0, "mood +15")

func test_runaway_wait() -> void:
	var st = _run("crisis_runaway", "等他自己回來")[0]
	assert_eq(st.get_value("flag.runaway_weeks"), 2, "back in 2 weeks")
	assert_eq(_delta(st, "bond.master"), -5.0, "bond -5")
	assert_eq(st.num("trait.carefree"), 3.0, "carefree +3")
	assert_eq(st.get_value("flag.runaway_jianghu_event"), true, "jianghu event while away")


# --- 官差盤查 -------------------------------------------------------------- #

func test_officer_options_text() -> void:
	var r := _run("daily_officer_inspection", "", {"inn.facility.secret_cellar": true})
	assert_eq(r[1], ["照實指認", "替客人遮掩", "帶客人從地窖離開"], "option texts")
	r = _run("daily_officer_inspection", "")
	assert_eq(r[1].size(), 2, "no cellar hides option")

func test_officer_report() -> void:
	var st = _run("daily_officer_inspection", "照實指認", {"time.month": 14})[0]
	assert_eq(_delta(st, "align.chivalry"), 1.0, "chivalry +1")
	assert_eq(_delta(st, "favor.lu_qingshan"), 3.0, "lu +3")
	assert_eq(_delta(st, "inn.fame"), -3.0, "fame -3")
	assert_eq(st.get_value("flag.evil_guest_banned_until_month"), 17, "evil guests stay away one season")

func test_officer_cover_success() -> void:
	var st = _run("daily_officer_inspection", "替客人遮掩", {"attr.charm": 30})[0]
	assert_eq(st.num("trait.cunning"), 2.0, "cunning +2")
	assert_eq(_delta(st, "align.evil"), 1.0, "evil +1")
	assert_eq(_delta(st, "res.silver"), 50.0, "silver +50")

func test_officer_cover_failure() -> void:
	var st = _run("daily_officer_inspection", "替客人遮掩", {"attr.charm": 29})[0]
	assert_eq(_delta(st, "res.silver"), -30.0, "fine 30")
	assert_eq(_delta(st, "favor.lu_qingshan"), -5.0, "lu -5")
	assert_eq(st.num("trait.cunning"), 0.0, "no cunning")

func test_officer_cellar() -> void:
	var st = _run("daily_officer_inspection", "帶客人從地窖離開", {"inn.facility.secret_cellar": true})[0]
	assert_eq(st.num("trait.carefree"), 2.0, "carefree +2")
	assert_eq(_delta(st, "inn.fame"), 2.0, "fame +2")
	assert_eq(_delta(st, "favor.ye_tan"), 0.0, "not met ye_tan: no favor")
	st = _run("daily_officer_inspection", "帶客人從地窖離開", {"inn.facility.secret_cellar": true, "flag.met_ye_tan": true})[0]
	assert_eq(_delta(st, "favor.ye_tan"), 2.0, "met ye_tan: +2")


# --- 第 6 章 --------------------------------------------------------------- #

## 跑第 6 章：三向抉擇挑 main_pick（0 出手、1 報信、2 藏貨），其他抉擇挑第 1 項。
func _run_ch06(main_pick: int, won: bool, overrides: Dictionary = {}, core_defaults := false) -> Dictionary:
	var st = _state(overrides.merged({"time.month": 6}, true), core_defaults)
	var story = Story.new(st)
	var fights := []
	story.resolve_fight = func(enemy_id: String, ctx: Dictionary) -> Dictionary:
		fights.append(enemy_id)
		return {"won": won, "effects": [{"op": "add", "key": "state.hp", "value": -20}]}
	assert_true(story.start_chapter(6), "chapter 6 starts")
	var screens := []
	var gaps := []
	var since := 0
	var main_choice := []
	for _i in 500:
		var step: Dictionary = story.next_step()
		if step["type"] == "screen":
			screens.append(step)
			since += 1
		elif step["type"] == "choices":
			gaps.append(since)
			since = 0
			var idx := 0
			if step["choices"].size() == 3 and step["choices"][0]["text"].begins_with("出手"):
				main_choice = step["choices"].map(func(c): return c["text"])
				idx = main_pick
			story.choose(idx)
		elif step["type"] == "fight":
			gaps.append(since)
			since = 0
		else:
			gaps.append(since)
			break
	assert_eq(story.bridge.errors, [], "no ink errors")
	return {"state": st, "fights": fights, "screens": screens, "gaps": gaps, "main_choice": main_choice}

func test_ch06_main_choice_texts() -> void:
	var r := _run_ch06(0, true)
	assert_eq(r["main_choice"].size(), 3, "three-way choice")
	assert_true(r["main_choice"][0].begins_with("出手") and r["main_choice"][1].begins_with("報信") and r["main_choice"][2].begins_with("藏貨"), "出手、報信、藏貨")

func test_ch06_fight_in_every_branch() -> void:
	for pick in 3:
		var r := _run_ch06(pick, true)
		assert_eq(r["fights"], ["horse_bandit"], "duel vs horse_bandit, branch %d" % pick)
		assert_eq(r["state"].get_value("flag.ch06_choice"), pick + 1, "choice flag")
		assert_eq(r["state"].num("state.hp"), 80.0, "fight effects applied")

func test_ch06_lei_favor() -> void:
	var expected := [5.0, 2.0, 3.0]
	for pick in 3:
		var lost := _run_ch06(pick, false)
		assert_eq(lost["state"].num("favor.lei_zhenyue"), expected[pick], "favor after loss, branch %d" % pick)
		assert_true(lost["state"].get_value("flag.ch06_won_duel") != true, "no win flag")
		var won := _run_ch06(pick, true)
		assert_eq(won["state"].num("favor.lei_zhenyue"), expected[pick] + 2.0, "win adds +2, branch %d" % pick)
		assert_eq(_delta(won["state"], "inn.fame"), 1.0, "main-story win: fame +1")

func test_ch06_stable_makes_escort_regular() -> void:
	assert_eq(_run_ch06(0, true, {"inn.facility.stable": true})["state"].get_value("flag.zhenyuan_regular"), true, "stable")
	assert_eq(_run_ch06(0, true)["state"].get_value("flag.zhenyuan_regular"), null, "no stable")

func test_ch06_writing_rules() -> void:
	for pick in 3:
		for won in [true, false]:
			var r := _run_ch06(pick, won)
			for g in r["gaps"]:
				assert_true(g >= 1 and g <= 5, "choice every <=5 screens (branch %d): %s" % [pick, str(r["gaps"])])
			var chars := 0
			for s in r["screens"]:
				var used := 0
				for l in s["lines"]:
					used += InkBridge.display_lines(l, 20)
					chars += l.length()
				assert_true(used <= 3, "<=3 lines per screen: " + str(s["lines"]))
			assert_true(chars >= 900, "a playthrough has substance (%d chars)" % chars)

func test_ch06_with_core_style_defaults() -> void:
	# 核心 GameState 的旗標預設為 false（不是 null）：Ink 的 flag__ch06_choice 會先被同步成 false。
	for pick in 3:
		var r := _run_ch06(pick, true, {}, true)
		assert_eq(r["state"].get_value("flag.ch06_choice"), pick + 1, "choice flag with core defaults")
		assert_eq(r["state"].get_value("flag.zhenyuan_regular"), false, "no stable")
