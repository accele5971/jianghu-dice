extends "res://tests/test_case.gd"
## 成長公式與功課數值；期望值依 04_養成系統 / 05_客棧經營 的表格手算。

const GameState = preload("res://scripts/core/game_state.gd")
const Growth = preload("res://scripts/core/growth.gd")


func _state(month := 13, fatigue := 0, mood := 50):
	var gs = GameState.new()  # 預設開局：根骨 10(×0.8)、內力 15、身法 18、悟性 25(×1.2)、膽識 12、魅力 15
	gs.set_value("time.month", month)
	gs.set_value("state.fatigue", fatigue)
	gs.set_value("state.mood", mood)
	return gs


func test_fatigue_mood_diminishing_bands() -> void:
	var g = Growth.new()
	assert_almost(g.fatigue_coef(0), 1.0, 0.0001, "f0")
	assert_almost(g.fatigue_coef(39), 1.0, 0.0001, "f39")
	assert_almost(g.fatigue_coef(40), 0.8, 0.0001, "f40")
	assert_almost(g.fatigue_coef(69), 0.8, 0.0001, "f69")
	assert_almost(g.fatigue_coef(70), 0.5, 0.0001, "f70")
	assert_almost(g.fatigue_coef(89), 0.5, 0.0001, "f89")
	assert_almost(g.mood_coef(29), 0.7, 0.0001, "m29")
	assert_almost(g.mood_coef(30), 1.0, 0.0001, "m30")
	assert_almost(g.mood_coef(69), 1.0, 0.0001, "m69")
	assert_almost(g.mood_coef(70), 1.2, 0.0001, "m70")
	assert_almost(g.mood_coef(100), 1.2, 0.0001, "m100")
	assert_almost(g.diminishing_coef(39.9), 1.0, 0.0001, "d39.9")
	assert_almost(g.diminishing_coef(40), 0.6, 0.0001, "d40")
	assert_almost(g.diminishing_coef(69.9), 0.6, 0.0001, "d69.9")
	assert_almost(g.diminishing_coef(70), 0.3, 0.0001, "d70")
	assert_almost(g.period_coef("agility", 12), 1.2, 0.0001, "y1 agility")
	assert_almost(g.period_coef("constitution", 1), 1.2, 0.0001, "y1 constitution")
	assert_almost(g.period_coef("agility", 13), 1.0, 0.0001, "y2 agility")
	assert_almost(g.period_coef("insight", 25), 1.2, 0.0001, "y3 insight")
	assert_almost(g.period_coef("insight", 24), 1.0, 0.0001, "y2 insight")


func test_illness_and_collapse_bands() -> void:
	var g = Growth.new()
	var gs = _state(13, 69)
	assert_almost(g.illness_chance(gs), 0.0, 0.0001, "69 no illness")
	gs.set_value("state.fatigue", 70)
	assert_almost(g.illness_chance(gs), 0.1, 0.0001, "70 = 10%")
	gs.set_value("state.fatigue", 89)
	assert_almost(g.illness_chance(gs), 0.1, 0.0001, "89 = 10%")
	assert_true(not g.is_collapsed(gs), "89 not collapsed")
	gs.set_value("state.fatigue", 90)
	assert_true(g.is_collapsed(gs), "90 collapsed")


func test_train_attr_year1_period() -> void:
	# 身法 18、第一年 ×1.2：1 × 1 × 1 × 1 × 1 × 1.2 = 1.2
	var g = Growth.new()
	var gs = _state(1)
	assert_eq(g.can_do(gs, "train_attr", {"attr": "agility"}), "", "can train agility")
	var r: Dictionary = g.apply_activity(gs, "train_attr", {"attr": "agility"})
	assert_almost(r["gains"]["agility"], 1.2, 0.0001, "gain")
	assert_almost(gs.get_value("attr.agility"), 19.2, 0.0001, "agility")
	assert_eq(gs.get_value("state.fatigue"), 12, "fatigue +12")
	assert_eq(gs.get_value("state.mood"), 48, "mood -2")
	# 根骨天賦偏低 ×0.8 × 第一年 ×1.2 = 0.96
	g.apply_activity(gs, "train_attr", {"attr": "constitution"})
	assert_almost(gs.get_value("attr.constitution"), 10.96, 0.0001, "constitution")
	assert_eq(g.can_do(gs, "train_attr", {"attr": "charm"}), "invalid_attr", "charm not trainable")


func test_full_formula_combination() -> void:
	# 師父指點悟性：2 × 疲倦 0.8 × 愉悅 1.2 × 天賦 1.2 × 遞減(45) 0.6 × 第二年 1.0 = 1.3824
	var g = Growth.new()
	var gs = _state(13, 50, 75)
	gs.set_value("attr.insight", 45)
	gs.set_value("bond.master", 20)
	assert_almost(g.growth_amount(gs, "insight", 2.0, "master_guidance"), 1.3824, 0.0001, "guidance insight")
	# 根骨：1 × 精疲力竭 0.5 × 低落 0.7 × 天賦 0.8 × 遞減(72) 0.3 × 第一年 1.2 = 0.1008
	var gs2 = _state(5, 75, 20)
	gs2.set_value("attr.constitution", 72)
	assert_almost(g.growth_amount(gs2, "constitution", 1.0, "train_attr"), 0.1008, 0.00001, "worst case")
	# 第三年讀書：1 × 天賦 1.2 × 第三年 1.2 = 1.44
	var gs3 = _state(25)
	g.apply_activity(gs3, "study")
	assert_almost(gs3.get_value("attr.insight"), 26.44, 0.0001, "y3 study")


func test_master_guidance_rules() -> void:
	var g = Growth.new()
	var gs = _state(13)
	assert_eq(g.can_do(gs, "master_guidance", {"attr": "insight"}), "invalid_attr", "陌生：只能根骨身法")
	assert_eq(g.can_do(gs, "master_guidance", {"attr": "agility"}), "", "陌生：身法可")
	g.apply_activity(gs, "master_guidance", {"attr": "agility"})
	assert_almost(gs.get_value("attr.agility"), 20.0, 0.0001, "+2")
	assert_eq(gs.get_value("bond.master"), 12, "bond +2")
	assert_eq(gs.get_value("state.fatigue"), 10, "fatigue +10")
	assert_eq(gs.get_value("state.mood"), 52, "mood +2")
	assert_eq(g.can_do(gs, "master_guidance", {"attr": "agility"}), "weekly_limit", "每週限 1 次")
	g.week_start(gs)
	gs.set_value("bond.master", 20)
	assert_eq(g.can_do(gs, "master_guidance", {"attr": "insight"}), "", "親近：全部資質")


func test_simple_activities() -> void:
	var g = Growth.new()
	var gs = _state(13, 30)
	g.apply_activity(gs, "meditate")
	assert_almost(gs.get_value("attr.inner_power"), 16.0, 0.0001, "meditate inner +1")
	assert_eq(gs.get_value("state.fatigue"), 15, "meditate -15")
	assert_eq(gs.get_value("state.mood"), 53, "meditate +3")
	g.apply_activity(gs, "rest")
	assert_eq(gs.get_value("state.fatigue"), 0, "rest -25 clamps")
	assert_eq(gs.get_value("state.mood"), 58, "rest +5")
	g.apply_activity(gs, "study")
	assert_almost(gs.get_value("attr.insight"), 26.2, 0.0001, "study 1 × talent 1.2")
	assert_eq(gs.get_value("state.mood"), 57, "study -1")
	g.apply_activity(gs, "socialize")
	assert_almost(gs.get_value("attr.charm"), 16.0, 0.0001, "socialize charm +1")
	assert_almost(gs.get_value("attr.courage"), 12.5, 0.0001, "socialize courage +0.5")
	assert_eq(gs.get_value("res.silver"), 90, "socialize -10")
	gs.set_value("res.silver", 9)
	assert_eq(g.can_do(gs, "socialize"), "no_silver", "needs 10 silver")


func test_chores_income_by_level() -> void:
	var g = Growth.new()
	var gs = _state(13)
	gs.set_value("res.silver", 0)
	g.apply_activity(gs, "chores")
	assert_eq(gs.get_value("res.silver"), 30, "lv1 30")
	assert_almost(gs.get_value("attr.charm"), 15.5, 0.0001, "charm +0.5")
	assert_eq(gs.get_value("state.fatigue"), 8, "fatigue +8")
	gs.set_value("inn.level", 3)
	g.apply_activity(gs, "chores")
	assert_eq(gs.get_value("res.silver"), 70, "lv3 +40")
	gs.set_value("flag.hung_plaque", true)
	g.apply_activity(gs, "chores")
	assert_eq(gs.get_value("res.silver"), 115, "lv3 + 盟主匾額 +45")


func test_facility_activities() -> void:
	var g = Growth.new()
	var gs = _state(13)
	assert_eq(g.can_do(gs, "cook"), "missing_facility", "cook needs kitchen")
	gs.inn["facilities"] = ["kitchen", "training_ground", "pharmacy"]
	gs.inn["guests"] = ["merchant"]
	assert_eq(g.can_do(gs, "spar", {"art": "basic_fist"}), "no_guest", "spar needs escort/wanderer")
	gs.inn["guests"] = ["merchant", "escort"]
	assert_eq(g.can_do(gs, "spar", {"art": "basic_fist"}), "", "spar ok")
	assert_eq(g.can_do(gs, "spar"), "no_art", "spar needs art")
	g.apply_activity(gs, "cook")
	assert_almost(gs.get_value("attr.charm"), 15.5, 0.0001, "cook charm")
	assert_almost(gs.get_value("attr.insight"), 25.6, 0.0001, "cook insight 0.5×1.2")
	assert_eq(gs.get_value("inn.fame"), 6, "cook fame +1")
	g.apply_activity(gs, "cook")
	assert_eq(gs.get_value("inn.fame"), 6, "fame limited once per month")
	gs.set_value("time.month", 14)
	g.apply_activity(gs, "cook")
	assert_eq(gs.get_value("inn.fame"), 7, "next month again")
	var fat: int = gs.get_value("state.fatigue")
	g.apply_activity(gs, "spar", {"art": "basic_fist"})
	assert_almost(gs.get_value("attr.courage"), 13.0, 0.0001, "spar courage +1")
	assert_eq(gs.get_value("state.fatigue"), fat + 10, "spar fatigue")
	# 熟練 6 ×（1 + 悟性 26.2 × 0.01）
	var ins: float = 26.8  # 三次掌勺後的悟性
	assert_almost(gs.get_value("art.basic_fist.xp"), 6.0 * (1.0 + ins * 0.01), 0.01, "spar xp")
	var silver: int = gs.get_value("res.silver")
	g.apply_activity(gs, "herbalism")
	assert_eq(gs.get_value("res.silver"), silver + 15, "herbalism +15")
	assert_eq(gs.get_value("favor.bai_zhiqiu"), 1, "bai favor +1")


func test_study_room_bonus() -> void:
	var g = Growth.new()
	var gs = _state(13)
	gs.inn["facilities"] = ["study_room"]
	g.apply_activity(gs, "study")
	assert_almost(gs.get_value("attr.insight"), 26.8, 0.0001, "1 × 1.2 × 1.5")
	assert_eq(gs.get_value("state.mood"), 50, "書房：不扣心境")
	gs.inn["disabled"] = ["study_room"]
	g.apply_activity(gs, "study")
	assert_eq(gs.get_value("state.mood"), 49, "停用時恢復 -1")


func test_train_art_xp_with_insight() -> void:
	# 10 ×（1 + 25 × 0.01）= 12.5；疲倦 ×0.8 → 10.0
	var g = Growth.new()
	var gs = _state(13)
	g.apply_activity(gs, "train_art", {"art": "liuyun_sword"})
	assert_almost(gs.get_value("art.liuyun_sword.xp"), 12.5, 0.0001, "xp fresh")
	gs.set_value("state.fatigue", 45)
	g.apply_activity(gs, "train_art", {"art": "liuyun_sword"})
	assert_almost(gs.get_value("art.liuyun_sword.xp"), 22.5, 0.0001, "xp tired")


func test_internal_injury_halves_training() -> void:
	var g = Growth.new()
	var gs = _state(13)
	gs.set_value("flag.internal_injury_weeks", 2)
	g.apply_activity(gs, "train_attr", {"attr": "agility"})
	assert_almost(gs.get_value("attr.agility"), 18.5, 0.0001, "×0.5")
	g.apply_activity(gs, "meditate")
	assert_almost(gs.get_value("attr.inner_power"), 16.0, 0.0001, "meditate unaffected")
	g.week_end(gs)
	g.week_end(gs)
	assert_eq(gs.get_value("flag.internal_injury_weeks"), 0, "heals after 2 weeks")


func test_weekly_fatigue_net_plus_9() -> void:
	# 企劃：練功 2 + 指點 1 + 靜坐 1 → 每週淨增約 9（12+12+10−15−10）
	var g = Growth.new()
	var gs = _state(13, 30)
	g.week_start(gs)
	g.apply_activity(gs, "train_attr", {"attr": "agility"})
	g.apply_activity(gs, "train_art", {"art": "x"})
	g.apply_activity(gs, "master_guidance", {"attr": "agility"})
	g.apply_activity(gs, "meditate")
	assert_eq(gs.get_value("state.fatigue"), 39, "30 → 39")


func test_bond_decay_after_4_weeks() -> void:
	var g = Growth.new()
	var gs = _state(13)
	gs.set_value("bond.master", 30)
	var seen := []
	for i in 5:
		g.week_start(gs)
		g.week_end(gs)
		seen.append(gs.get_value("bond.master"))
	assert_eq(seen, [30, 30, 30, 27, 24], "第 4 週起每週 −3")
	g.week_start(gs)
	g.apply_activity(gs, "master_guidance", {"attr": "agility"})
	g.week_end(gs)
	assert_eq(gs.get_value("bond.master"), 26, "guidance resets counter, +2")
	g.week_start(gs)
	g.week_end(gs)
	assert_eq(gs.get_value("bond.master"), 26, "counter restarted")


func test_low_mood_weeks_counter() -> void:
	var g = Growth.new()
	var gs = _state(13, 0, 20)
	g.week_end(gs)
	g.week_end(gs)
	assert_eq(gs.get_value("state.low_mood_weeks"), 2, "two low weeks")
	assert_true(gs.check_conditions([{"key": "state.low_mood_weeks", "gte": 2}]), "離家出走 condition")
	gs.set_value("state.mood", 30)
	g.week_end(gs)
	assert_eq(gs.get_value("state.low_mood_weeks"), 0, "reset")


func test_policy_response_bonus() -> void:
	var g = Growth.new()
	var gs = _state(13)
	g.set_teaching_policy(gs, "strict")
	assert_eq(g.record_policy_response(gs, "kind"), 0, "mismatch")
	assert_eq(g.record_policy_response(gs, "strict"), 3, "match +3")
	assert_eq(gs.get_value("bond.master"), 13, "bond")


func _quarter(g, gs, counts: Dictionary) -> Dictionary:
	gs.sched["quarter_counts"] = counts
	var n := 0
	for k in counts:
		n += counts[k]
	gs.sched["quarter_slots"] = n
	return g.quarter_end(gs)


func test_personality_quarter_points_and_dominant() -> void:
	var g = Growth.new()
	var gs = _state(3)
	g.set_teaching_policy(gs, "strict")
	# 讀書 + 靜坐 = 24/48 = 一半 → 沉靜 +2；嚴師剛毅 +6；差 4 > 3 → 單一主傾向
	var rep := _quarter(g, gs, {"study": 12, "meditate": 12, "train_attr": 24})
	assert_eq(rep["trait_points"], {"steadfast": 6, "calm": 2}, "points")
	assert_eq(gs.dominant_traits, ["steadfast"], "dominant")
	# 放任：灑脫 +3、狡黠 +3；外出結交過半 → 灑脫 +2 → 剛毅 6、灑脫 5 → 差 1 → 兩者兼具
	gs.set_value("time.month", 6)
	g.set_teaching_policy(gs, "lenient")
	rep = _quarter(g, gs, {"socialize": 30, "rest": 18})
	assert_eq(gs.get_value("trait.carefree"), 5, "carefree")
	assert_eq(gs.get_value("trait.cunning"), 3, "cunning")
	assert_eq(gs.dominant_traits, ["steadfast", "carefree"], "both")
	assert_eq(gs.get_value("trait.secondary"), "carefree", "secondary key")
	assert_eq(gs.sched["quarter_slots"], 0, "counters reset")


func test_personality_both_margin_is_inclusive() -> void:
	var g = Growth.new()
	var gs = _state(3)
	gs.set_value("trait.calm", 10)
	gs.set_value("trait.cunning", 7)
	assert_eq(g.compute_dominant(gs), ["calm", "cunning"], "差 3 = 兩者兼具")
	gs.set_value("trait.cunning", 6)
	assert_eq(g.compute_dominant(gs), ["calm"], "差 4 = 單一")


func test_personality_locks_after_year3_spring() -> void:
	var g = Growth.new()
	var gs = _state(27)
	g.set_teaching_policy(gs, "kind")
	_quarter(g, gs, {"rest": 48})
	assert_true(not gs.trait_locked, "winter y3 not locked")
	gs.set_value("time.month", 30)
	_quarter(g, gs, {"rest": 48})
	assert_true(gs.trait_locked, "locked after month 30")
	assert_eq(gs.dominant_traits, ["calm"], "calm dominant")
	assert_eq(gs.get_value("trait.calm"), 12, "two kind quarters")
	gs.set_value("time.month", 33)
	g.set_teaching_policy(gs, "strict")
	gs.set_value("trait.steadfast", 50)
	_quarter(g, gs, {"rest": 48})
	assert_eq(gs.dominant_traits, ["calm"], "dominant frozen")
	assert_eq(gs.get_value("trait.steadfast"), 50, "no policy points after lock")
