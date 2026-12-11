## 客棧經營（docs/design/05_客棧經營.md）：月結、規模升級、設施、夥計、店規、受損與修繕、住店客人。
## 所有數值來自 data/inn.json。狀態存在 GameState（inn.* 鍵與 GameState.inn 字典）。
##
##   const Inn = preload("res://scripts/core/inn.gd")
##   var inn = Inn.new()
##   var report = inn.settle_month(state, rng, {"repair": true})
extends RefCounted

const GameState = preload("res://scripts/core/game_state.gd")
const Calendar = preload("res://scripts/core/calendar.gd")

var data: Dictionary


func _init(inn_data = null) -> void:
	data = inn_data if inn_data != null else GameState.load_json(GameState.INN_PATH)


func level_info(level: int) -> Dictionary:
	return data["levels"][clampi(level, 1, data["levels"].size()) - 1]


func current_level_info(state) -> Dictionary:
	return level_info(state.get_value("inn.level"))


# --- 打雜收入（時段結束時直接入帳，不經過月結） ------------------------

static func chores_income_for(inn_data: Dictionary, state) -> int:
	var ci: Dictionary = inn_data["chores_income"]
	var income: int = int(ci["base"]) + int(ci["per_level"]) * (int(state.get_value("inn.level")) - 1)
	var bonus: Dictionary = ci.get("flag_bonus", {})
	for flag in bonus:
		var v = state.get_value(flag)
		if v == true or ((v is int or v is float) and v > 0):
			income += int(bonus[flag])
	return income


func chores_income(state) -> int:
	return chores_income_for(data, state)


# --- 營收計算 -----------------------------------------------------------

func _active_facility_data(state) -> Array:
	var out := []
	for id in state.inn["facilities"]:
		if state.has_facility(id):
			out.append(data["facilities"][id])
	return out


func season_coef(state, season: String) -> float:
	var c: float = data["season_coef"][season]
	for f in _active_facility_data(state):
		var ov: Dictionary = f.get("season_coef_override", {})
		if ov.has(season):
			c = float(ov[season])
	return c


func damage_info(state) -> Dictionary:
	var d: int = state.get_value("inn.damage")
	return data["damage"].get(str(d), {})


## 客流（人次）= 客房數 × 8 ×（1 + 名聲 ÷ 100）× 季節係數 × 設施季節加成 × 受損係數。
func guest_flow(state, month: int = -1) -> float:
	if month < 0:
		month = state.get_value("time.month")
	var season := Calendar.season_of(month)
	var flow: float = float(current_level_info(state)["rooms"]) * float(data["guests_per_room"])
	flow *= 1.0 + float(state.get_value("inn.fame")) / 100.0
	flow *= season_coef(state, season)
	for f in _active_facility_data(state):
		flow *= float(f.get("season_guest_mult", {}).get(season, 1.0))
	flow *= float(damage_info(state).get("guest_mult", 1.0))
	return flow


## 客單價 = 基礎 3 兩 + 廚房 / 酒窖各 +1。
func price(state) -> int:
	var p: int = data["base_price"]
	for f in _active_facility_data(state):
		p += int(f.get("price_bonus", 0))
	return p


func revenue_coef(state, month: int) -> float:
	var c: float = data["policies"][state.inn["policy"]]["revenue_coef"]
	c *= 1.0 + float(data["staff"]["revenue_bonus"]) * int(state.inn["staff"])
	if float(month) in data["away"]["months"].map(func(x): return float(x)):
		c *= float(data["away"]["revenue_coef"])
	return c


## 營收 = 客流 × 客單價 × 店規係數 ×（1 + 夥計加成）× 離鎮係數，四捨五入；另加設施固定收入（藥房）。
func revenue(state, month: int = -1) -> Dictionary:
	if month < 0:
		month = state.get_value("time.month")
	var flow := guest_flow(state, month)
	var guests_rev := roundi(flow * price(state) * revenue_coef(state, month))
	var flat := 0
	if not damage_info(state).get("closed", false):
		for f in _active_facility_data(state):
			flat += int(f.get("monthly_income", 0))
	return {"guests": flow, "price": price(state), "guest_revenue": guests_rev, "facility_income": flat, "total": guests_rev + flat}


func repair_cost(state) -> int:
	return int(damage_info(state).get("repair_cost", 0))


func expenses(state, repair := false) -> Dictionary:
	var upkeep: int = current_level_info(state)["upkeep"]
	var wages: int = int(data["staff"]["wage"]) * int(state.inn["staff"])
	var rep := repair_cost(state) if repair else 0
	return {"upkeep": upkeep, "wages": wages, "repair": rep, "total": upkeep + wages + rep}


# --- 月結 ---------------------------------------------------------------

## 月底結算。options.repair = true 時嘗試修繕（結算後銀兩不夠付修繕費則不修）。
## 銀兩不足時改為賒帳（inn.debt），賒帳期間每月名聲 −2；有結餘時先還債。
func settle_month(state, rng: RandomNumberGenerator = null, options := {}) -> Dictionary:
	var month: int = state.get_value("time.month")
	_ensure_damage_disabled(state, rng)
	var rev := revenue(state, month)
	var base_exp := expenses(state, false)
	var silver: int = state.get_value("res.silver")
	var debt: int = state.get_value("inn.debt")
	var net: int = rev["total"] - base_exp["total"]

	var repaired := false
	var repair_paid := 0
	if options.get("repair", false) and int(state.get_value("inn.damage")) > 0:
		var cost := repair_cost(state)
		if silver + net - debt >= cost:
			repair_paid = cost
			net -= cost
			repaired = true

	var total := silver + net
	if total < 0:
		debt += -total
		total = 0
	if debt > 0 and total > 0:
		var pay := mini(debt, total)
		debt -= pay
		total -= pay
	state.set_value("res.silver", total)
	state.set_value("inn.debt", debt)

	if repaired:
		state.set_value("inn.damage", 0)
		state.inn["disabled"] = []

	var fame_delta: int = int(data["policies"][state.inn["policy"]]["monthly_fame"])
	for f in _active_facility_data(state):
		fame_delta += int(f.get("monthly_fame", 0))
	if debt > 0:
		fame_delta += int(data["debt_fame_per_month"])
	state.add_value("inn.fame", fame_delta)

	return {
		"month": month,
		"season": Calendar.season_of(month),
		"guests": rev["guests"],
		"price": rev["price"],
		"revenue": rev["total"],
		"upkeep": base_exp["upkeep"],
		"wages": base_exp["wages"],
		"repair": repair_paid,
		"expenses": base_exp["total"] + repair_paid,
		"net": rev["total"] - base_exp["total"] - repair_paid,
		"silver": total,
		"debt": debt,
		"fame_delta": fame_delta,
		"repaired": repaired,
	}


## 受損 2（半毀）時隨機停用設施（每次受損只抽一次，修繕後恢復）。
func _ensure_damage_disabled(state, rng: RandomNumberGenerator) -> void:
	var need: int = int(damage_info(state).get("disable_facilities", 0))
	var disabled: Array = state.inn["disabled"]
	if need <= disabled.size():
		return
	var candidates := []
	for id in state.inn["facilities"]:
		if not (id in disabled):
			candidates.append(id)
	while disabled.size() < need and candidates.size() > 0:
		var i := rng.randi_range(0, candidates.size() - 1) if rng != null else 0
		disabled.append(candidates[i])
		candidates.remove_at(i)


# --- 規模升級 -----------------------------------------------------------

## 回傳空字串表示可升級，否則為原因：max_level / fame / year / silver / debt。
func can_upgrade(state) -> String:
	var lvl: int = state.get_value("inn.level")
	if lvl >= data["levels"].size():
		return "max_level"
	var nxt := level_info(lvl + 1)
	if int(state.get_value("inn.fame")) < int(nxt["fame_req"]):
		return "fame"
	if int(state.get_value("time.year")) < int(nxt["min_year"]):
		return "year"
	if data.get("upgrade_requires_no_debt", true) and int(state.get_value("inn.debt")) > 0:
		return "debt"
	if int(state.get_value("res.silver")) < int(nxt["cost"]):
		return "silver"
	return ""


func upgrade(state) -> bool:
	if can_upgrade(state) != "":
		return false
	var lvl: int = state.get_value("inn.level")
	state.add_value("res.silver", -int(level_info(lvl + 1)["cost"]))
	state.set_value("inn.level", lvl + 1)
	state.add_value("inn.fame", int(data["fame_per_upgrade"]))
	return true


# --- 設施 ---------------------------------------------------------------

func free_slots(state) -> int:
	return int(current_level_info(state)["facility_slots"]) - state.inn["facilities"].size()


## 回傳空字串表示可建，否則：unknown / built / level / slots / silver。
func can_build(state, id: String) -> String:
	if not data["facilities"].has(id):
		return "unknown"
	if id in state.inn["facilities"]:
		return "built"
	var f: Dictionary = data["facilities"][id]
	if int(state.get_value("inn.level")) < int(f["min_level"]):
		return "level"
	if free_slots(state) <= 0:
		return "slots"
	if int(state.get_value("res.silver")) < int(f["cost"]):
		return "silver"
	return ""


func build(state, id: String) -> bool:
	if can_build(state, id) != "":
		return false
	state.add_value("res.silver", -int(data["facilities"][id]["cost"]))
	state.inn["facilities"].append(id)
	return true


## 拆除設施，退還一半費用（無條件捨去）。回傳退款，未建則回傳 -1。
func demolish(state, id: String) -> int:
	if not (id in state.inn["facilities"]):
		return -1
	var refund := int(floor(float(data["facilities"][id]["cost"]) * float(data["demolish_refund"])))
	state.inn["facilities"].erase(id)
	state.inn["disabled"].erase(id)
	state.add_value("res.silver", refund)
	return refund


# --- 夥計 ---------------------------------------------------------------

func max_staff(state) -> int:
	return int(current_level_info(state)["max_staff"])


func hire_staff(state) -> bool:
	if int(state.inn["staff"]) >= max_staff(state):
		return false
	state.inn["staff"] = int(state.inn["staff"]) + 1
	return true


func dismiss_staff(state) -> bool:
	if int(state.inn["staff"]) <= 0:
		return false
	state.inn["staff"] = int(state.inn["staff"]) - 1
	return true


# --- 店規 ---------------------------------------------------------------

func set_policy(state, id: String) -> bool:
	if not data["policies"].has(id):
		return false
	state.inn["policy"] = id
	return true


## 季末：本季店規對徒弟的影響（狡黠、邪道值等）。
func quarter_end(state) -> Array:
	return state.apply_effects(data["policies"][state.inn["policy"]].get("quarterly_effects", []))


# --- 住店客人 -----------------------------------------------------------

func guest_eligible(state, id: String) -> bool:
	var g: Dictionary = data["guests"]["types"][id]
	for conds in g.get("any_of", [[]]):
		if state.check_conditions(conds):
			return true
	return false


## 每月初抽出 3–5 種住店客人（不足時全部入住；always 的客人必定在）。
func roll_guests(state, rng: RandomNumberGenerator) -> Array:
	var gd: Dictionary = data["guests"]
	var always := []
	var pool := []
	for id in gd["types"]:
		if not guest_eligible(state, id):
			continue
		if gd["types"][id].get("always", false):
			always.append(id)
		else:
			pool.append(id)
	var count := rng.randi_range(int(gd["count_min"]), int(gd["count_max"]))
	for i in range(pool.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var t = pool[i]
		pool[i] = pool[j]
		pool[j] = t
	var picked := always.duplicate()
	for id in pool:
		if picked.size() >= count:
			break
		picked.append(id)
	state.inn["guests"] = picked
	state.inn["guests_month"] = state.get_value("time.month")
	return picked
