## 闖蕩流程測試：假的過招結算器、固定種子。
extends "res://tests/test_case.gd"

const Expedition = preload("res://scripts/core/expedition.gd")
const FakeState = preload("res://tests/story/fake_state.gd")

var fight_calls: Array = []
var event_calls: Array = []


func _map(loc_overrides: Dictionary = {}, root_overrides: Dictionary = {}) -> Dictionary:
	var m: Dictionary = Expedition.load_map()
	for loc in m["locations"]:
		if loc_overrides.has(loc["id"]):
			loc.merge(loc_overrides[loc["id"]], true)
	m.merge(root_overrides, true)
	return m


func _state(overrides: Dictionary = {}):
	var v := {"time.month": 4, "state.hp": 100, "state.mood": 50, "res.silver": 100,
		"attr.agility": 15, "attr.insight": 20, "attr.constitution": 15, "attr.inner_power": 15}
	v.merge(overrides, true)
	return FakeState.new(v)


## won_pattern：依序回傳勝負；用完後一律勝。
func _fighter(won_pattern: Array = [], hp_cost := 10) -> Callable:
	fight_calls = []
	return func(enemy_id: String, ctx: Dictionary) -> Dictionary:
		fight_calls.append({"enemy_id": enemy_id, "ctx": ctx})
		var won: bool = won_pattern[fight_calls.size() - 1] if fight_calls.size() <= won_pattern.size() else true
		return {"won": won, "effects": [{"op": "add", "key": "state.hp", "value": -hp_cost}]}


func _exp(m: Dictionary, st, seed_value := 1, fighter: Callable = Callable(), events: Callable = Callable()):
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	if not fighter.is_valid():
		fighter = _fighter()
	return Expedition.new(m, st, rng, fighter, events)


func _pick(exp, type: String) -> int:
	var opts: Array = exp.get_options()
	for i in opts.size():
		if opts[i]["type"] == type:
			return i
	return 0


# --- 開放條件 --------------------------------------------------------------- #

func _unlocked_ids(st) -> Array:
	var e = _exp(_map(), st)
	var out := []
	for l in e.list_locations():
		if l["unlocked"]:
			out.append(l["id"])
	return out

func test_unlock_by_month() -> void:
	assert_eq(_unlocked_ids(_state({"time.month": 1})), ["huangsha_ridge", "laohe_bend", "liuquan_town"], "start")
	assert_true("tujiu_fort" in _unlocked_ids(_state({"time.month": 4})), "禿鷲寨 第一年春")
	assert_true(not ("qili_beacon" in _unlocked_ids(_state({"time.month": 6}))), "七里烽燧 not before summer")
	assert_true("qili_beacon" in _unlocked_ids(_state({"time.month": 7})), "七里烽燧 第一年夏")
	var y2 := _unlocked_ids(_state({"time.month": 13}))
	assert_true("xiliang_city" in y2 and "nameless_temple" in y2, "第二年起")
	assert_true(not ("chiya_valley" in y2) and not ("baicao_valley" in y2) and not ("yanmen_pass" in y2), "chapter-gated year-2 places")
	assert_true("chiya_valley" in _unlocked_ids(_state({"time.month": 17})), "赤崖谷 第 17 章")
	assert_true("yanmen_pass" in _unlocked_ids(_state({"time.month": 20})), "雁門關 第 18 章後")
	assert_true("baicao_valley" in _unlocked_ids(_state({"time.month": 22})), "百草谷 第 22 章")
	var y3 := _unlocked_ids(_state({"time.month": 25}))
	assert_true("zhongzhou_road" in y3 and not ("tianji_ruins" in y3), "中州官道 第三年")
	assert_true("tianji_ruins" in _unlocked_ids(_state({"time.month": 28})), "天機閣 第 28 章")
	assert_true(not ("mingjian_terrace" in _unlocked_ids(_state({"time.month": 36}))), "鳴劍台 story only")

func test_unlock_alternatives() -> void:
	assert_true(not ("xiliang_city" in _unlocked_ids(_state({"time.month": 10}))), "西涼城 needs stable in year 1")
	assert_true("xiliang_city" in _unlocked_ids(_state({"time.month": 10, "inn.facility.stable": true})), "馬廄提前到第一年秋")
	assert_true(not ("xiliang_city" in _unlocked_ids(_state({"time.month": 9, "inn.facility.stable": true}))), "not before autumn")
	assert_true("chiya_valley" in _unlocked_ids(_state({"time.month": 5, "align.evil": 20})), "赤崖谷 邪道值 20")
	assert_true("baicao_valley" in _unlocked_ids(_state({"time.month": 5, "favor.bai_zhiqiu": 40})), "百草谷 白知秋好感 40")

func test_story_months_replace_expedition() -> void:
	var st = _state({"time.month": 9})
	var e = _exp(_map(), st)
	assert_eq(e.can_start("huangsha_ridge")["reason"], "story_month", "ch9 is a main mission")
	assert_eq(e.story_override(9)["location"], "liuquan_town", "ch9 柳泉鎮")
	for m in [18, 19]:
		assert_eq(e.story_override(m)["location"], "yanmen_pass", "ch%d 雁門關" % m)
	for m in [31, 32, 33, 34, 35]:
		assert_eq(e.story_override(m)["location"], "mingjian_terrace", "ch%d 鳴劍台" % m)
	assert_true(e.story_override(10).is_empty(), "ch10 free")
	assert_eq(e.can_start("mingjian_terrace")["reason"], "story_only", "鳴劍台 can't be chosen")


# --- 路費 ----------------------------------------------------------------- #

func test_travel_cost_and_stable_discount() -> void:
	var st = _state({"time.month": 25})
	var e = _exp(_map(), st)
	assert_eq(e.travel_cost(e.get_location("huangsha_ridge")), 0, "near free")
	assert_eq(e.travel_cost(e.get_location("xiliang_city")), 20, "mid 20")
	assert_eq(e.travel_cost(e.get_location("zhongzhou_road")), 50, "far 50")
	st.values["inn.facility.stable"] = true
	assert_eq(e.travel_cost(e.get_location("xiliang_city")), 10, "stable halves mid")
	assert_eq(e.travel_cost(e.get_location("zhongzhou_road")), 25, "stable halves far")
	assert_true(e.start("zhongzhou_road"), "start")
	assert_eq(st.num("res.silver"), 75.0, "cost paid")

func test_not_enough_silver() -> void:
	var e = _exp(_map(), _state({"time.month": 25, "res.silver": 49}))
	assert_eq(e.can_start("zhongzhou_road")["reason"], "not_enough_silver", "49 < 50")
	assert_true(not e.start("zhongzhou_road"), "refused")


# --- 三段行程 ------------------------------------------------------------- #

func test_two_path_options_with_type_hints() -> void:
	var names := {"fight": "過招", "event": "事件", "explore": "探索", "rest": "休整"}
	for s in range(1, 30):
		var e = _exp(_map(), _state(), s)
		e.start("huangsha_ridge")
		var opts: Array = e.get_options()
		assert_eq(opts.size(), 2, "two paths (seed %d)" % s)
		assert_true(opts[0]["type"] != opts[1]["type"], "different types (seed %d)" % s)
		for o in opts:
			assert_eq(o["name"], names[o["type"]], "type name")
			assert_true(o["hint"] != "", "hint")

func test_full_run_first_visit_boss() -> void:
	var st = _state({"time.month": 4})
	var e = _exp(_map(), st, 7, _fighter())
	assert_true(e.start("tujiu_fort"), "start")
	e.choose_path(0)
	e.choose_path(0)
	var opts: Array = e.get_options()
	assert_eq(opts.size(), 1, "final segment fixed")
	assert_eq(opts[0]["type"], "boss", "first visit: boss")
	var seg: Dictionary = e.choose_path(0)
	assert_eq(seg["fights"][-1]["enemy_id"], "bandit_chief", "寨主")
	assert_true(fight_calls[-1]["ctx"]["is_boss"], "boss context")
	assert_true(e.is_finished(), "finished")
	var sum: Dictionary = e.get_summary()
	assert_eq(sum["outcome"], "completed", "completed")
	assert_eq(sum["segments"].size(), 3, "three segments")
	assert_eq(st.get_value("flag.cleared_tujiu_fort"), true, "cleared")
	assert_eq(st.get_value("flag.manual_duangu_gong"), true, "《鍛骨功》")
	assert_true(st.num("inn.fame") >= 6.0, "剿平山寨 +5 and win +1")
	assert_eq(st.get_value("flag.visited_tujiu_fort"), true, "visited")

func test_second_visit_final_segment_is_normal() -> void:
	var st = _state({"time.month": 4, "flag.cleared_tujiu_fort": true})
	var e = _exp(_map(), st, 3)
	e.start("tujiu_fort")
	e.choose_path(_pick(e, "rest"))
	e.choose_path(_pick(e, "rest"))
	assert_eq(e.get_options().size(), 2, "two paths again")
	assert_true(not e.get_options()[0]["finale"], "no finale")

func test_early_return_keeps_gains() -> void:
	var st = _state()
	var e = _exp(_map({"huangsha_ridge": {"segment_weights": {"fight": 1}}}), st, 5)
	assert_true(not e.can_return(), "cannot return before the first segment")
	e.start("huangsha_ridge")
	assert_true(not e.can_return(), "still before first segment")
	e.choose_path(0)
	assert_true(e.can_return(), "after segment 1")
	var sum: Dictionary = e.return_home()
	assert_eq(sum["outcome"], "returned", "returned")
	assert_eq(sum["segments"].size(), 1, "one segment")
	assert_true(sum["silver_gained"] > 0, "fight silver")
	assert_eq(st.num("res.silver"), 100.0 + sum["silver_gained"], "kept everything")
	assert_true(e.is_finished(), "finished")

func test_defeat_halves_silver_and_injures() -> void:
	var st = _state({"teach.policy": "kind", "bond.master": 10})
	var e = _exp(_map({"huangsha_ridge": {"segment_weights": {"fight": 1}}}), st, 11, _fighter([true, false]))
	e.start("huangsha_ridge")
	e.choose_path(0)
	var gained: int = int(st.num("res.silver") - 100.0)
	assert_true(gained > 0, "won silver first")
	var seg: Dictionary = e.choose_path(0)
	assert_true(seg["defeated"], "lost second fight")
	var sum: Dictionary = e.get_summary()
	assert_eq(sum["outcome"], "defeated", "defeated")
	assert_eq(st.num("res.silver"), 100.0 + floorf(gained * 0.5), "silver from this run halved")
	assert_eq(sum["silver_lost"], gained - int(floorf(gained * 0.5)), "lost amount")
	assert_eq(st.get_value("flag.internal_injury_weeks"), 2, "內傷 2 週")
	assert_eq(st.num("bond.master"), 12.0, "慈師 +2")

func test_defeat_without_kind_policy() -> void:
	var st = _state({"bond.master": 10})
	var e = _exp(_map({"huangsha_ridge": {"segment_weights": {"fight": 1}}}), st, 11, _fighter([false]))
	e.start("huangsha_ridge")
	e.choose_path(0)
	assert_eq(e.get_summary()["outcome"], "defeated", "defeated in segment 1")
	assert_eq(st.num("bond.master"), 10.0, "no bond change")
	assert_eq(st.num("res.silver"), 100.0, "nothing gained, nothing lost")

func test_determinism() -> void:
	var a = _exp(_map(), _state(), 42)
	var b = _exp(_map(), _state(), 42)
	a.start("huangsha_ridge")
	b.start("huangsha_ridge")
	for _i in 3:
		a.choose_path(0)
		b.choose_path(0)
	assert_eq(a.get_summary(), b.get_summary(), "same seed, same run")


# --- 路段類型 --------------------------------------------------------------- #

func test_rest_and_autumn_bonus() -> void:
	var st = _state({"time.month": 4, "state.hp": 50})
	var e = _exp(_map({"huangsha_ridge": {"segment_weights": {"rest": 1}}}), st)
	e.start("huangsha_ridge")
	e.choose_path(0)
	assert_eq(st.num("state.hp"), 70.0, "hp +20")
	assert_eq(st.num("state.mood"), 53.0, "mood +3")
	st = _state({"time.month": 10, "state.hp": 50})
	e = _exp(_map({"huangsha_ridge": {"segment_weights": {"rest": 1}}}), st)
	e.start("huangsha_ridge")
	e.choose_path(0)
	assert_eq(st.num("state.hp"), 80.0, "autumn hp +30")
	assert_almost(st.num("state.mood"), 54.5, 0.001, "autumn mood +4.5")

func test_explore_check() -> void:
	var m := _map({"huangsha_ridge": {"segment_weights": {"explore": 1}}})
	var st = _state({"attr.agility": 10, "attr.insight": 19})
	var e = _exp(m, st)
	e.start("huangsha_ridge")
	assert_true(not e.choose_path(0)["explore_success"], "19 < 20")
	assert_eq(st.num("res.silver"), 100.0, "no reward")
	st = _state({"attr.agility": 10, "attr.insight": 20})
	e = _exp(m, st)
	e.start("huangsha_ridge")
	assert_true(e.choose_path(0)["explore_success"], "insight counts")
	assert_true(st.num("res.silver") > 100.0, "silver found")
	st = _state({"attr.agility": 12, "attr.insight": 0, "flag.learned_tasha_xing": true})
	assert_eq(_exp(m, st).explore_score(), 22.0, "輕功 bonus")

func test_event_segment_runs_event_and_marks_seen() -> void:
	event_calls = []
	var st = _state()
	var runner := func(event_id: String, ctx: Dictionary) -> Dictionary:
		event_calls.append([event_id, ctx["location_id"]])
		var effs := [{"op": "add", "key": "res.silver", "value": 15}]
		st.apply_effects(effs) # 模擬 InkBridge 已套用
		return {"completed": true, "effects": effs}
	var e = _exp(_map({"huangsha_ridge": {"segment_weights": {"event": 1, "rest": 1}}}), st, 2, Callable(), runner)
	e.start("huangsha_ridge")
	var seg: Dictionary = e.choose_path(_pick(e, "event"))
	assert_eq(event_calls.size(), 1, "event run")
	assert_true(seg["event_id"] in e.location["event_slots"], "slot id")
	assert_eq(st.get_value("flag.seen_" + seg["event_id"]), true, "seen")
	assert_eq(st.num("res.silver"), 115.0, "effects not applied twice")
	e.return_home()
	assert_eq(e.get_summary()["silver_gained"], 15, "event silver counted")
	var loc := {}
	for l in e.list_locations():
		if l["id"] == "huangsha_ridge":
			loc = l
	assert_eq([loc["events_seen"], loc["events_total"]], [1, 4], "map shows events seen")

func test_no_event_option_when_all_seen() -> void:
	var st = _state({"flag.seen_jh_huangsha_01": true, "flag.seen_jh_huangsha_02": true,
		"flag.seen_jh_huangsha_03": true, "flag.seen_jh_huangsha_04": true})
	for s in range(1, 20):
		var e = _exp(_map(), st, s)
		e.start("huangsha_ridge")
		for o in e.get_options():
			assert_true(o["type"] != "event", "no event path")


# --- 季節 ----------------------------------------------------------------- #

func test_winter_risk_and_ice_path() -> void:
	var e = _exp(_map(), _state({"time.month": 1}))
	assert_eq(e.effective_risk(e.get_location("huangsha_ridge")), 2, "黃沙嶺 winter +1")
	assert_eq(e.effective_risk(e.get_location("laohe_bend")), 1, "老河灣 no risk change")
	e.start("laohe_bend")
	var opts: Array = e.get_options()
	assert_eq(opts.size(), 3, "冰面多一條路")
	assert_eq(opts[2]["label"], "冰面", "label")
	e = _exp(_map(), _state({"time.month": 4}))
	assert_eq(e.effective_risk(e.get_location("huangsha_ridge")), 1, "spring normal")
	e.start("laohe_bend")
	assert_eq(e.get_options().size(), 2, "no ice in spring")

func test_chiya_summer_heat() -> void:
	var st = _state({"time.month": 20, "state.hp": 100})
	var e = _exp(_map({"chiya_valley": {"segment_weights": {"rest": 1}}}), st)
	e.start("chiya_valley")
	e.choose_path(0)
	assert_eq(st.num("state.hp"), 100.0, "-5 heat then +20 rest, capped")
	st = _state({"time.month": 20, "state.hp": 5})
	e = _exp(_map({"chiya_valley": {"segment_weights": {"rest": 1}}}), st)
	e.start("chiya_valley")
	assert_true(e.choose_path(0)["defeated"], "heat brings hp to 0")
	assert_eq(st.get_value("flag.internal_injury_weeks"), 2, "injured")


# --- 同行者 --------------------------------------------------------------- #

func test_companion_assist_once_and_favor() -> void:
	var st = _state({"favor.lei_zhenyue": 40, "favor.ye_tan": 39})
	var e = _exp(_map({"huangsha_ridge": {"segment_weights": {"fight": 1}}}), st, 9, _fighter())
	assert_eq(e.available_companions(), ["lei_zhenyue"], "favor 40 needed")
	assert_eq(e.can_start("huangsha_ridge", "ye_tan")["reason"], "companion_unavailable", "39 too low")
	assert_true(e.start("huangsha_ridge", "lei_zhenyue"), "start with Lei")
	e.choose_path(0)
	e.choose_path(0)
	assert_eq(fight_calls[0]["ctx"]["assist"]["companion"], "lei_zhenyue", "assist in first fight")
	assert_eq(fight_calls[0]["ctx"]["assist"]["style"], "gang", "剛招")
	assert_true(fight_calls[1]["ctx"]["assist"].is_empty(), "only once")
	e.return_home()
	assert_eq(st.num("favor.lei_zhenyue"), 42.0, "favor +2 after the run")

func test_wen_xiaolou_does_not_assist_but_helps_explore() -> void:
	var st = _state({"favor.wen_xiaolou": 50, "attr.agility": 10, "attr.insight": 10})
	var e = _exp(_map({"huangsha_ridge": {"segment_weights": {"fight": 1}}}), st, 9, _fighter())
	e.start("huangsha_ridge", "wen_xiaolou")
	assert_eq(e.explore_score(), 20.0, "探索 +10")
	e.choose_path(0)
	assert_true(fight_calls[0]["ctx"]["assist"].is_empty(), "不出手")

func test_ye_tan_skips_a_fight_in_chiya_and_conflicts_on_road() -> void:
	var st = _state({"time.month": 17, "favor.ye_tan": 50})
	var e = _exp(_map({"chiya_valley": {"segment_weights": {"fight": 1}}}), st, 4, _fighter())
	e.start("chiya_valley", "ye_tan")
	var seg: Dictionary = e.choose_path(0)
	assert_true(seg["fights"][0]["skipped"], "first fight skipped")
	assert_eq(fight_calls.size(), 0, "resolver not called")
	e.choose_path(0)
	assert_eq(fight_calls.size(), 1, "second fight happens")
	st = _state({"time.month": 25, "favor.ye_tan": 50})
	e = _exp(_map({"zhongzhou_road": {"segment_weights": {"rest": 1}}}), st, 4, _fighter())
	e.start("zhongzhou_road", "ye_tan")
	seg = e.choose_path(0)
	assert_eq(seg["fights"].size(), 1, "conflict: extra fight on a rest segment")
	e.choose_path(0)
	assert_eq(fight_calls.size(), 1, "only once per run")

func test_chiya_high_chivalry_extra_fight() -> void:
	var st = _state({"time.month": 17, "align.chivalry": 40})
	var e = _exp(_map({"chiya_valley": {"segment_weights": {"rest": 1}}}), st, 4, _fighter())
	e.start("chiya_valley")
	e.choose_path(0)
	e.choose_path(0)
	assert_eq(fight_calls.size(), 2, "one extra fight per segment")
	st = _state({"time.month": 17, "align.chivalry": 39})
	e = _exp(_map({"chiya_valley": {"segment_weights": {"rest": 1}}}), st, 4, _fighter())
	e.start("chiya_valley")
	e.choose_path(0)
	assert_eq(fight_calls.size(), 0, "no extra fight")

func test_finale_main_event_requires_companion() -> void:
	event_calls = []
	var runner := func(event_id: String, _ctx: Dictionary) -> Dictionary:
		event_calls.append(event_id)
		return {"completed": true, "effects": []}
	var m := _map({"baicao_valley": {"segment_weights": {"rest": 1}}})
	var st = _state({"time.month": 22})
	var e = _exp(m, st, 1, Callable(), runner)
	e.start("baicao_valley")
	e.choose_path(0)
	e.choose_path(0)
	assert_true(not e.get_options()[0]["finale"], "no 白知秋: normal final segment")
	st = _state({"time.month": 22, "favor.bai_zhiqiu": 40})
	e = _exp(m, st, 1, Callable(), runner)
	e.start("baicao_valley", "bai_zhiqiu")
	e.choose_path(0)
	e.choose_path(0)
	assert_eq(e.get_options()[0]["type"], "main_event", "main event with 白知秋")
	e.choose_path(0)
	assert_eq(event_calls, ["jh_baicao_main"], "main event run")
	assert_eq(st.get_value("flag.cleared_baicao_valley"), true, "cleared")


# --- 奇遇 ----------------------------------------------------------------- #

func test_encounter_chance_doubled_on_explore_only() -> void:
	var e = _exp(_map(), _state())
	assert_almost(e.encounter_chance("explore"), 0.06, 0.0001, "3% x2")
	assert_eq(e.encounter_chance("fight"), 0.0, "only explore")
	assert_eq(e.encounter_chance("rest"), 0.0, "only explore")

func test_encounter_triggers_once() -> void:
	var m := _map({"huangsha_ridge": {"segment_weights": {"explore": 1}}},
		{"encounter_rules": {"base_chance": 0.5, "segment_multiplier": {"explore": 2}, "allowed_segment_types": ["explore"]}})
	var st = _state({"time.month": 7, "attr.agility": 50})
	var e = _exp(m, st, 1)
	e.start("huangsha_ridge")
	var seg: Dictionary = e.choose_path(0)
	assert_eq(seg.get("encounter", ""), "sandstorm_night", "沙暴夜")
	assert_eq(st.get_value("flag.manual_tasha_xing"), true, "《踏沙行》")
	assert_true(e.eligible_encounters().is_empty(), "once per playthrough")

func test_encounter_conditions() -> void:
	var m := _map()
	var e = _exp(m, _state({"time.month": 4, "attr.agility": 50}))
	e.start("huangsha_ridge")
	assert_true(e.eligible_encounters().is_empty(), "沙暴夜 is summer only")
	e = _exp(m, _state({"time.month": 7, "attr.agility": 49}))
	e.start("huangsha_ridge")
	assert_true(e.eligible_encounters().is_empty(), "agility 49")
	e = _exp(m, _state({"time.month": 28 + 1, "attr.insight": 65, "favor.wen_xiaolou": 40}))
	e.start("tianji_ruins")
	assert_true(e.eligible_encounters().is_empty(), "天機殘局 needs 溫小樓")
	e = _exp(m, _state({"time.month": 29, "attr.insight": 65, "favor.wen_xiaolou": 40}))
	e.start("tianji_ruins", "wen_xiaolou")
	assert_eq(e.eligible_encounters().map(func(x): return x["id"]), ["tianji_endgame"], "with 溫小樓 in spring")

func test_event_records_filter_slots() -> void:
	var st = _state({"time.month": 4})
	var e = _exp(_map({"huangsha_ridge": {"segment_weights": {"event": 1}}}), st, 1, Callable(),
		func(_id, _ctx): return {"completed": true, "effects": []})
	var summer_only := {"conditions": [{"key": "time.month", "gte": 7}]}
	e.event_records = {"jh_huangsha_01": summer_only, "jh_huangsha_02": summer_only, "jh_huangsha_03": summer_only}
	e.start("huangsha_ridge")
	assert_eq(e.choose_path(0)["event_id"], "jh_huangsha_04", "only the unrestricted slot is eligible")
