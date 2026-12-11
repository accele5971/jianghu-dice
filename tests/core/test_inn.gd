extends "res://tests/test_case.gd"
## 客棧月結與升級；期望值依 05_客棧經營 的公式手算。

const GameState = preload("res://scripts/core/game_state.gd")
const Inn = preload("res://scripts/core/inn.gd")


func _state(level := 1, fame := 5, month := 4):
	var gs = GameState.new()
	gs.set_value("inn.level", level)
	gs.set_value("inn.fame", fame)
	gs.set_value("time.month", month)
	return gs


func _rng(seed := 7) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = seed
	return r


func test_reference_revenue_table() -> void:
	var inn = Inn.new()
	# Lv1 名聲 5 春季：2 × 8 × 1.05 = 16.8 人次 × 3 兩 = 50.4 → 50（表：約 50）
	var gs = _state(1, 5)
	assert_almost(inn.guest_flow(gs), 16.8, 0.0001, "lv1 flow")
	assert_eq(inn.revenue(gs)["total"], 50, "lv1 revenue")
	# Lv2 名聲 15 + 廚房：4 × 8 × 1.15 × 4 = 147.2 → 147（表：約 150）
	gs = _state(2, 15)
	gs.inn["facilities"] = ["kitchen"]
	assert_eq(inn.revenue(gs)["total"], 147, "lv2 revenue")
	# Lv3 名聲 35 + 廚房：6 × 8 × 1.35 × 4 = 259.2 → 259（表：約 270）
	gs = _state(3, 35)
	gs.inn["facilities"] = ["kitchen"]
	assert_eq(inn.revenue(gs)["total"], 259, "lv3 revenue")
	# Lv4 名聲 55 + 廚房 + 酒窖：8 × 8 × 1.55 × 5 = 496（表：約 450，見 core.md 企劃矛盾）
	gs = _state(4, 55)
	gs.inn["facilities"] = ["kitchen", "cellar"]
	assert_eq(inn.revenue(gs)["total"], 496, "lv4 revenue")
	# Lv5 名聲 75 + 廚房 + 酒窖：10 × 8 × 1.75 × 5 = 700（表：約 700）
	gs = _state(5, 75)
	gs.inn["facilities"] = ["kitchen", "cellar"]
	assert_eq(inn.revenue(gs)["total"], 700, "lv5 revenue")


func test_season_and_facility_modifiers() -> void:
	var inn = Inn.new()
	var gs = _state(1, 5, 1)
	# 冬季 ×0.7：16.8 × 0.7 × 3 = 35.28 → 35
	assert_eq(inn.revenue(gs)["total"], 35, "winter")
	gs = _state(2, 15, 1)
	gs.inn["facilities"] = ["kitchen", "cellar"]
	# 酒窖：冬季 ×0.9 → 36.8 × 0.9 × 5 = 165.6 → 166
	assert_eq(inn.revenue(gs)["total"], 166, "cellar winter")
	gs = _state(2, 15, 7)
	gs.inn["facilities"] = ["kitchen", "stable"]
	# 夏季 ×1.2，馬廄再 ×1.2：36.8 × 1.44 × 4 = 211.968 → 212
	assert_eq(inn.revenue(gs)["total"], 212, "stable summer")
	gs = _state(3, 35)
	gs.inn["facilities"] = ["kitchen", "pharmacy"]
	assert_eq(inn.revenue(gs)["total"], 259 + 40, "pharmacy +40")


func test_policy_staff_and_away() -> void:
	var inn = Inn.new()
	var gs = _state(3, 35)
	gs.inn["facilities"] = ["kitchen"]
	inn.set_policy(gs, "jianghu_rules")
	assert_eq(inn.revenue(gs)["total"], roundi(259.2 * 1.2), "江湖規矩 ×1.2")
	inn.set_policy(gs, "charity")
	assert_eq(inn.revenue(gs)["total"], roundi(259.2 * 0.7), "濟貧施粥 ×0.7")
	inn.set_policy(gs, "honest")
	assert_true(inn.hire_staff(gs), "hire 1")
	assert_true(not inn.hire_staff(gs), "lv3 max 1")
	assert_eq(inn.revenue(gs)["total"], roundi(259.2 * 1.2), "夥計 +20%")
	assert_eq(inn.expenses(gs)["total"], 50 + 40, "upkeep + wage")
	gs.set_value("time.month", 31)
	# 第 31 月為第三年夏季：×1.2 季節、×1.2 夥計、×0.6 赴會
	assert_eq(inn.revenue(gs)["total"], roundi(259.2 * 1.2 * 1.2 * 0.6), "赴會期間 ×0.6")


func test_monthly_settlement() -> void:
	var inn = Inn.new()
	var gs = _state(1, 5)
	var rep: Dictionary = inn.settle_month(gs, _rng())
	assert_eq(rep["revenue"], 50, "revenue")
	assert_eq(rep["expenses"], 10, "upkeep")
	assert_eq(rep["net"], 40, "net")
	assert_eq(gs.get_value("res.silver"), 140, "silver")
	assert_eq(gs.get_value("inn.fame"), 6, "童叟無欺 +1")


func test_debt_and_fame_penalty() -> void:
	var inn = Inn.new()
	var gs = _state(2, 20)
	gs.set_value("inn.damage", 3)  # 全毀：停業
	gs.inn["staff"] = 1
	gs.set_value("res.silver", 10)
	var rep: Dictionary = inn.settle_month(gs, _rng())
	assert_eq(rep["revenue"], 0, "closed")
	assert_eq(gs.get_value("res.silver"), 0, "silver 0")
	assert_eq(gs.get_value("inn.debt"), 55, "10 − 25 − 40 → 賒 55")
	assert_eq(gs.get_value("inn.fame"), 19, "+1 −2")
	assert_eq(inn.can_upgrade(gs), "fame", "lv3 needs fame first")
	gs.set_value("inn.damage", 0)
	gs.inn["staff"] = 0
	gs.set_value("res.silver", 100)
	# 4 × 8 × 1.19 × 3 = 114.24 → 114；114 − 25 = 89；100 + 89 = 189；還 55 → 134
	inn.settle_month(gs, _rng())
	assert_eq(gs.get_value("inn.debt"), 0, "paid off")
	assert_eq(gs.get_value("res.silver"), 134, "after repay")
	assert_eq(gs.get_value("inn.fame"), 20, "no penalty after repay")


func test_damage_and_repair() -> void:
	var inn = Inn.new()
	var gs = _state(1, 5)
	gs.set_value("inn.damage", 1)
	# 輕微：客流 −25% → 16.8 × 0.75 × 3 = 37.8 → 38
	assert_eq(inn.revenue(gs)["total"], 38, "damage 1")
	gs.set_value("res.silver", 1000)
	var rep: Dictionary = inn.settle_month(gs, _rng(), {"repair": true})
	assert_true(rep["repaired"], "repaired")
	assert_eq(gs.get_value("inn.damage"), 0, "damage cleared")
	assert_eq(gs.get_value("res.silver"), 1000 + 38 - 10 - 200, "repair 200")
	# 修繕費不夠就不修
	gs.set_value("inn.damage", 3)
	gs.set_value("res.silver", 500)
	rep = inn.settle_month(gs, _rng(), {"repair": true})
	assert_true(not rep["repaired"], "cannot afford 1000")
	assert_eq(gs.get_value("inn.damage"), 3, "still destroyed")


func test_damage2_disables_a_facility() -> void:
	var inn = Inn.new()
	var gs = _state(3, 35)
	gs.inn["facilities"] = ["kitchen", "storyteller_stage"]
	gs.set_value("inn.damage", 2)
	inn.settle_month(gs, _rng(3))
	assert_eq(gs.inn["disabled"].size(), 1, "one disabled")
	var off: String = gs.inn["disabled"][0]
	assert_true(not gs.has_facility(off), "disabled facility inactive")
	inn.settle_month(gs, _rng(4))
	assert_eq(gs.inn["disabled"], [off], "same facility stays disabled")
	gs.set_value("res.silver", 2000)
	inn.settle_month(gs, _rng(), {"repair": true})
	assert_eq(gs.inn["disabled"].size(), 0, "repair restores")


func test_upgrade_conditions() -> void:
	var inn = Inn.new()
	var gs = _state(1, 5, 4)
	gs.set_value("res.silver", 1000)
	assert_eq(inn.can_upgrade(gs), "fame", "lv2 needs fame 15")
	gs.set_value("inn.fame", 15)
	gs.set_value("res.silver", 199)
	assert_eq(inn.can_upgrade(gs), "silver", "needs 200")
	gs.set_value("res.silver", 200)
	assert_true(inn.upgrade(gs), "upgrade to 2")
	assert_eq(gs.get_value("inn.level"), 2, "level 2")
	assert_eq(gs.get_value("res.silver"), 0, "paid 200")
	assert_eq(gs.get_value("inn.fame"), 20, "升級名聲 +5")
	gs.set_value("inn.fame", 35)
	gs.set_value("res.silver", 600)
	gs.set_value("time.month", 12)
	assert_eq(inn.can_upgrade(gs), "year", "lv3 needs year 2")
	gs.set_value("time.month", 13)
	gs.set_value("inn.debt", 5)
	assert_eq(inn.can_upgrade(gs), "debt", "no upgrade while in debt")
	gs.set_value("inn.debt", 0)
	assert_true(inn.upgrade(gs), "upgrade to 3")
	gs.set_value("inn.level", 4)
	gs.set_value("inn.fame", 80)
	gs.set_value("res.silver", 5000)
	gs.set_value("time.month", 24)
	assert_eq(inn.can_upgrade(gs), "year", "lv5 needs year 3")
	gs.set_value("time.month", 25)
	assert_true(inn.upgrade(gs), "upgrade to 5")
	assert_eq(inn.can_upgrade(gs), "max_level", "max")


func test_facilities_slots_and_demolish() -> void:
	var inn = Inn.new()
	var gs = _state(1, 5)
	gs.set_value("res.silver", 2000)
	assert_eq(inn.can_build(gs, "cellar"), "level", "cellar needs lv2")
	assert_true(inn.build(gs, "kitchen"), "build kitchen")
	assert_eq(gs.get_value("res.silver"), 1850, "kitchen 150")
	assert_eq(inn.can_build(gs, "kitchen"), "built", "already built")
	gs.set_value("inn.level", 2)
	assert_true(inn.build(gs, "storyteller_stage"), "lv2 has 2 slots")
	assert_eq(inn.can_build(gs, "stable"), "slots", "slots full")
	assert_eq(inn.demolish(gs, "kitchen"), 75, "refund half")
	assert_eq(gs.get_value("res.silver"), 1850 - 200 + 75, "refunded")
	assert_eq(inn.can_build(gs, "stable"), "", "slot freed")
	gs.set_value("res.silver", 100)
	assert_eq(inn.can_build(gs, "stable"), "silver", "too poor")
	assert_eq(inn.demolish(gs, "kitchen"), -1, "not built")


func test_storyteller_and_policy_fame() -> void:
	var inn = Inn.new()
	var gs = _state(2, 20)
	gs.inn["facilities"] = ["storyteller_stage"]
	inn.set_policy(gs, "charity")
	inn.settle_month(gs, _rng())
	assert_eq(gs.get_value("inn.fame"), 24, "+3 施粥 +1 說書台")


func test_staff_limits() -> void:
	var inn = Inn.new()
	var gs = _state(1)
	assert_true(not inn.hire_staff(gs), "lv1 none")
	gs.set_value("inn.level", 4)
	assert_true(inn.hire_staff(gs) and inn.hire_staff(gs), "lv4 two")
	assert_true(not inn.hire_staff(gs), "no third")
	assert_eq(inn.expenses(gs)["wages"], 80, "2 × 40")


func test_chores_income_formula() -> void:
	var inn = Inn.new()
	var gs = _state(1)
	var expect := [30, 35, 40, 45, 50]
	for lvl in range(1, 6):
		gs.set_value("inn.level", lvl)
		assert_eq(inn.chores_income(gs), expect[lvl - 1], "lv%d" % lvl)


func test_policy_quarterly_effects() -> void:
	var inn = Inn.new()
	var gs = _state(3)
	inn.set_policy(gs, "jianghu_rules")
	inn.quarter_end(gs)
	assert_eq(gs.get_value("trait.cunning"), 2, "狡黠 +2")
	assert_eq(gs.get_value("align.evil"), 1, "邪道 +1")
	inn.set_policy(gs, "charity")
	inn.quarter_end(gs)
	assert_eq(gs.get_value("align.chivalry"), 2, "俠義 +2")
	assert_eq(gs.get_value("trait.calm"), 1, "沉靜 +1")


func test_guest_roll() -> void:
	var inn = Inn.new()
	var gs = _state(1, 5, 1)
	var g: Array = inn.roll_guests(gs, _rng())
	assert_eq(g, ["merchant"], "開局只有商旅")
	gs = _state(3, 30, 14)
	gs.inn["facilities"] = ["stable", "storyteller_stage", "secret_cellar"]
	for s in 20:
		g = inn.roll_guests(gs, _rng(s))
		assert_true(g.size() >= 3 and g.size() <= 5, "3–5 kinds")
		assert_true("merchant" in g, "merchant always")
	assert_true(inn.guest_eligible(gs, "escort"), "escort via stable")
	assert_true(gs.check_conditions([{"key": "inn.guest.merchant", "eq": true}]), "guest key")
