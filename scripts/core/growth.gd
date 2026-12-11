## 養成規則（docs/design/04_養成系統.md）：功課效果、成長公式、疲勞／心境、病倒與倒下、
## 師徒情誼、性格累積與季末定型。數值來自 data/growth.json 與 data/activities.json。
##
## 成長公式：實際成長 = 基礎值 × 疲勞係數 × 心境係數 × 天賦係數 × 遞減係數 × 成長期係數
##           （另乘內傷係數與設施加成，例如書房讀書 ×1.5）。
## 係數一律以「時段開始前」的疲勞、心境與該資質的值計算。
##
##   const Growth = preload("res://scripts/core/growth.gd")
##   var g = Growth.new()
##   if g.can_do(state, "train_attr", {"attr": "agility"}) == "":
##       g.apply_activity(state, "train_attr", {"attr": "agility"})
extends RefCounted

const GameState = preload("res://scripts/core/game_state.gd")
const Calendar = preload("res://scripts/core/calendar.gd")
const Inn = preload("res://scripts/core/inn.gd")

const ACTIVITIES_PATH := "res://data/activities.json"

var data: Dictionary
var activities: Dictionary
var activity_order: Array
var inn_data: Dictionary


func _init(growth_data = null, activities_data = null, inn_data_ = null) -> void:
	data = growth_data if growth_data != null else GameState.load_json(GameState.GROWTH_PATH)
	var ad = activities_data if activities_data != null else GameState.load_json(ACTIVITIES_PATH)
	activities = ad["activities"]
	activity_order = ad.get("order", activities.keys())
	inn_data = inn_data_ if inn_data_ != null else GameState.load_json(GameState.INN_PATH)


# --- 係數 ---------------------------------------------------------------

static func band_for(bands: Array, v: float) -> Dictionary:
	for b in bands:
		if b.get("below") == null or v < float(b["below"]):
			return b
	return bands[bands.size() - 1]


func fatigue_coef(fatigue: float) -> float:
	return float(band_for(data["fatigue_bands"], fatigue)["coef"])


func mood_coef(mood: float) -> float:
	return float(band_for(data["mood_bands"], mood)["coef"])


func diminishing_coef(value: float) -> float:
	return float(band_for(data["diminishing_bands"], value)["coef"])


func talent_coef(state, attr: String) -> float:
	return float(state.talent.get(attr, data["talent_coef"]["normal"]))


func period_coef(attr: String, month: int) -> float:
	var y := Calendar.year_of(month)
	var c := 1.0
	for p in data["growth_period"]:
		if int(p["year"]) == y and attr in p["attrs"]:
			c *= float(p["coef"])
	return c


func injury_coef(state, activity_id: String) -> float:
	var inj: Dictionary = data["internal_injury"]
	if activity_id in inj["activities"] and GameState._num(state.get_value(inj["flag"])) > 0:
		return float(inj["coef"])
	return 1.0


func illness_chance(state) -> float:
	return float(band_for(data["fatigue_bands"], state.get_value("state.fatigue")).get("illness_chance", 0.0))


func is_collapsed(state) -> bool:
	return band_for(data["fatigue_bands"], state.get_value("state.fatigue")).get("collapse", false)


## 單一資質的實際成長量（以目前狀態計算，不寫入）。
func growth_amount(state, attr: String, base: float, activity_id := "", extra_mult := 1.0) -> float:
	return base \
		* fatigue_coef(state.get_value("state.fatigue")) \
		* mood_coef(state.get_value("state.mood")) \
		* talent_coef(state, attr) \
		* diminishing_coef(state.get_value("attr." + attr)) \
		* period_coef(attr, state.get_value("time.month")) \
		* injury_coef(state, activity_id) \
		* extra_mult


## 武學熟練：基礎值 ×（1 + 悟性 × 每點加成）× 疲勞、心境係數（可關）× 內傷係數。
func art_xp_amount(state, base: float, activity_id := "") -> float:
	var cfg: Dictionary = data["art_xp"]
	var xp := base * (1.0 + float(state.get_value("attr.insight")) * float(cfg["insight_bonus_per_point"]))
	if cfg.get("apply_fatigue_mood", true):
		xp *= fatigue_coef(state.get_value("state.fatigue")) * mood_coef(state.get_value("state.mood"))
	return xp * injury_coef(state, activity_id)


# --- 功課 ---------------------------------------------------------------

func choice_attrs(state, activity_id: String) -> Array:
	var ch: Dictionary = activities[activity_id].get("choice", {})
	if ch.has("attrs"):
		return ch["attrs"]
	var allowed := []
	var bond: int = state.get_value("bond.master")
	for tier in ch.get("attrs_by_bond", []):
		if bond >= int(tier["min_bond"]):
			allowed = tier["attrs"]
	return allowed


func is_available(state, activity_id: String) -> bool:
	var a: Dictionary = activities.get(activity_id, {})
	return a.has("name") and (not a.has("requires_facility") or state.has_facility(a["requires_facility"]))


## 回傳空字串表示可以排；否則為原因：unknown_activity / missing_facility / no_guest /
## weekly_limit / no_silver / invalid_attr / no_art。
## week_counts 可傳入預排中的計數（驗證整週排程用），預設讀 state.sched.week_counts。
func can_do(state, activity_id: String, params := {}, week_counts = null) -> String:
	if not activities.has(activity_id):
		return "unknown_activity"
	var a: Dictionary = activities[activity_id]
	if a.has("requires_facility") and not state.has_facility(a["requires_facility"]):
		return "missing_facility"
	if a.has("requires_guest_any"):
		var ok := false
		for g in a["requires_guest_any"]:
			if g in state.inn["guests"]:
				ok = true
		if not ok:
			return "no_guest"
	var counts: Dictionary = week_counts if week_counts != null else state.sched["week_counts"]
	if a.has("max_per_week") and int(counts.get(activity_id, 0)) >= int(a["max_per_week"]):
		return "weekly_limit"
	if a.has("requires_silver") and int(state.get_value("res.silver")) < int(a["requires_silver"]):
		return "no_silver"
	if a.has("choice") and not (params.get("attr", "") in choice_attrs(state, activity_id)):
		return "invalid_attr"
	if a.has("art_xp") and str(params.get("art", "")) == "":
		return "no_art"
	return ""


## 執行一個功課時段（假設 can_do 已通過）。回傳實際變化。
func apply_activity(state, activity_id: String, params := {}) -> Dictionary:
	var a: Dictionary = activities[activity_id]
	var mods := {}
	for fid in a.get("facility_mods", {}):
		if state.has_facility(fid):
			mods.merge(a["facility_mods"][fid], true)
	var mult: float = mods.get("growth_mult", 1.0)

	# 先以時段前的狀態算出所有成長，再一次寫入。
	var gains := {}
	for at in a.get("growth", {}):
		gains[at] = gains.get(at, 0.0) + growth_amount(state, at, float(a["growth"][at]), activity_id, mult)
	if a.has("choice"):
		var at: String = params["attr"]
		gains[at] = gains.get(at, 0.0) + growth_amount(state, at, float(a["choice"]["amount"]), activity_id, mult)
	var xp := 0.0
	var art_key := ""
	if a.has("art_xp"):
		xp = art_xp_amount(state, float(a["art_xp"]), activity_id)
		art_key = "art.%s.xp" % params["art"]

	var fx := []
	for at in gains:
		fx.append({"op": "add", "key": "attr." + at, "value": gains[at]})
	if art_key != "":
		fx.append({"op": "add", "key": art_key, "value": xp})
	var fatigue: int = int(mods.get("fatigue", a.get("fatigue", 0)))
	var mood: int = int(mods.get("mood", a.get("mood", 0)))
	fx.append({"op": "add", "key": "state.fatigue", "value": fatigue})
	fx.append({"op": "add", "key": "state.mood", "value": mood})
	var silver: int = int(a.get("silver", 0))
	if a.get("silver_from_inn_chores", false):
		silver += Inn.chores_income_for(inn_data, state)
	if silver != 0:
		fx.append({"op": "add", "key": "res.silver", "value": silver})
	if a.has("bond"):
		fx.append({"op": "add", "key": "bond.master", "value": int(a["bond"])})
	for npc in a.get("favor", {}):
		fx.append({"op": "add", "key": "favor." + npc, "value": int(a["favor"][npc])})
	var fame := 0
	var month: int = state.get_value("time.month")
	if a.has("fame") and (not a.has("fame_limit_per_month") or int(state.sched["cook_fame_month"]) != month):
		fame = int(a["fame"])
		fx.append({"op": "add", "key": "inn.fame", "value": fame})
		if a.has("fame_limit_per_month"):
			state.sched["cook_fame_month"] = month
	var changes: Array = state.apply_effects(fx)

	var wc: Dictionary = state.sched["week_counts"]
	wc[activity_id] = int(wc.get(activity_id, 0)) + 1
	var qc: Dictionary = state.sched["quarter_counts"]
	qc[activity_id] = int(qc.get(activity_id, 0)) + 1
	state.sched["quarter_slots"] = int(state.sched["quarter_slots"]) + 1

	return {
		"activity": activity_id, "params": params, "gains": gains, "art_key": art_key, "art_xp": xp,
		"fatigue": fatigue, "mood": mood, "silver": silver, "fame": fame, "changes": changes,
	}


# --- 週 -----------------------------------------------------------------

## 每週開始：疲勞自然回落、重設每週計數。
func week_start(state) -> void:
	state.add_value("state.fatigue", -int(data["weekly_fatigue_recovery"]))
	state.sched["week_counts"] = {}
	state.set_value("state.ill", false)


## 每週結束：師父指點的情誼衰減、低落週數、內傷倒數。
func week_end(state) -> Dictionary:
	var report := {"bond_decay": 0}
	var b: Dictionary = data["bond"]
	if int(state.sched["week_counts"].get("master_guidance", 0)) > 0:
		state.sched["weeks_without_guidance"] = 0
	else:
		state.sched["weeks_without_guidance"] = int(state.sched["weeks_without_guidance"]) + 1
		if int(state.sched["weeks_without_guidance"]) >= int(b["no_guidance_decay_from_week"]):
			state.add_value("bond.master", int(b["no_guidance_decay"]))
			report["bond_decay"] = int(b["no_guidance_decay"])
	if int(state.get_value("state.mood")) < int(data["low_mood_threshold"]):
		state.add_value("state.low_mood_weeks", 1)
	else:
		state.set_value("state.low_mood_weeks", 0)
	var inj_flag: String = data["internal_injury"]["flag"]
	var inj = state.get_value(inj_flag)
	if GameState._num(inj) > 0:
		state.set_value(inj_flag, int(GameState._num(inj)) - 1)
	return report


# --- 師徒情誼與性格 -----------------------------------------------------

func set_teaching_policy(state, policy: String) -> bool:
	if not data["personality"]["policies"].has(policy):
		return false
	state.teach_policy = policy
	return true


## 事件回應的方針與本季教導方針一致時，師徒情誼 +3。回傳加了多少。
func record_policy_response(state, response_policy: String) -> int:
	if response_policy != state.teach_policy:
		return 0
	var bonus: int = data["bond"]["policy_consistent_bonus"]
	state.add_value("bond.master", bonus)
	return bonus


## 依點數排序後的主傾向；前兩名差距在 both_margin 以內時為「兩者兼具」。
func compute_dominant(state) -> Array:
	var order: Array = data["traits"]
	var sorted := order.duplicate()
	sorted.sort_custom(func(x, y):
		var px: int = state.get_value("trait." + x)
		var py: int = state.get_value("trait." + y)
		if px != py:
			return px > py
		return order.find(x) < order.find(y))
	var top: int = state.get_value("trait." + sorted[0])
	var second: int = state.get_value("trait." + sorted[1])
	if top - second <= int(data["personality"]["both_margin"]):
		return [sorted[0], sorted[1]]
	return [sorted[0]]


## 季末考校：教導方針與功課偏好的性格點數、定型主傾向、第三年春季後鎖定。
## 呼叫時 time.month 仍是季末那個月。之後由介面讓玩家選下一季的方針與店規。
func quarter_end(state) -> Dictionary:
	var p: Dictionary = data["personality"]
	var report := {"trait_points": {}, "dominant": state.dominant_traits, "locked": state.trait_locked}
	if not state.trait_locked:
		var pts := {}
		var pol: Dictionary = p["policies"][state.teach_policy]["traits"]
		for t in pol:
			pts[t] = int(pts.get(t, 0)) + int(pol[t])
		var total: int = state.sched["quarter_slots"]
		if total > 0:
			for rule in p["activity_share"]:
				var n := 0
				for act in rule["activities"]:
					n += int(state.sched["quarter_counts"].get(act, 0))
				if float(n) / float(total) >= float(rule["min_share"]):
					pts[rule["trait"]] = int(pts.get(rule["trait"], 0)) + int(rule["points"])
		for t in pts:
			state.add_value("trait." + t, pts[t])
		state.dominant_traits = compute_dominant(state)
		if int(state.get_value("time.month")) >= int(p["lock_after_month"]):
			state.trait_locked = true
		report = {"trait_points": pts, "dominant": state.dominant_traits, "locked": state.trait_locked}
	state.sched["quarter_counts"] = {}
	state.sched["quarter_slots"] = 0
	return report
