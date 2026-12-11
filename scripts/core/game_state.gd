## 遊戲狀態：所有模組共用的字串鍵（見 docs/ARCHITECTURE.md「共用狀態鍵」）。
##
## 公開介面（合約）：get_value(key)、apply_effects(effects)、check_conditions(conditions)、
## to_dict() / from_dict(d)。另有 set_value / add_value 便利方法。
##
## 鍵的範圍、型別與預設值來自 data/growth.json 的 state_keys / dynamic_keys。
## 未列出的 flag.* 與 art.<id>.xp 會動態建立。
## 唯讀的衍生鍵（可用於條件）：time.year、time.season、time.quarter、time.abs_week、
## teach.policy、trait.dominant、trait.secondary、trait.locked、bond.stage、
## inn.policy、inn.staff、inn.facility.<id>、inn.guest.<id>。
##
## 用法：
##   const GameState = preload("res://scripts/core/game_state.gd")
##   var gs = GameState.new()            # 預設開局
##   var gs2 = GameState.new("nimble")   # 依開局問答結果
extends RefCounted

const Calendar = preload("res://scripts/core/calendar.gd")

const GROWTH_PATH := "res://data/growth.json"
const INN_PATH := "res://data/inn.json"
const SAVE_VERSION := 1

static var _json_cache := {}

## growth.json 內容。
var data: Dictionary
## 純量鍵的目前值（只存被寫過或開局設定的鍵）。
var values := {}
## 資質 → 天賦係數。
var talent := {}
var profile_id := ""
## 教導方針：strict / kind / lenient。
var teach_policy := ""
## 主傾向（1 或 2 個性格 id；2 個為「兩者兼具」）。
var dominant_traits: Array = []
var trait_locked := false
## 客棧的結構性狀態（數值部分在 inn.level / inn.fame / inn.damage / inn.debt）。
var inn := {"facilities": [], "disabled": [], "guests": [], "guests_month": 0, "staff": 0, "policy": "honest"}
## 事件排程紀錄：seen（id → true）、cat_last_week（類別 → 週序）、bond_week（上次情誼事件週序）。
var events := {"seen": {}, "cat_last_week": {}, "bond_week": -100}
## 排程簿記（Schedule / Growth 使用）。
var sched := {}
var game_over := false


static func load_json(path: String) -> Variant:
	if not _json_cache.has(path):
		if not FileAccess.file_exists(path):
			return null
		var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
		if parsed == null:
			push_error("GameState: JSON 解析失敗 " + path)
			return null
		_json_cache[path] = parsed
	var d = _json_cache[path]
	return d.duplicate(true) if (d is Dictionary or d is Array) else d


static func clear_json_cache() -> void:
	_json_cache.clear()


func _init(profile := "", growth_data = null, inn_data = null) -> void:
	data = growth_data if growth_data != null else load_json(GROWTH_PATH)
	var idata = inn_data if inn_data != null else load_json(INN_PATH)
	_reset_sched()
	teach_policy = data["personality"]["default_policy"]
	if idata != null:
		inn["policy"] = idata.get("default_policy", "honest")
	for key in data["state_keys"]:
		values[key] = _coerce(key, data["state_keys"][key]["default"])
	apply_profile(profile if profile != "" else data["default_profile"])


func _reset_sched() -> void:
	sched = {
		"weeks_without_guidance": 0,
		"forced_rest_slots": 0,
		"week_counts": {},
		"quarter_counts": {},
		"quarter_slots": 0,
		"cook_fame_month": 0,
	}


## 套用開局問答的結果：初始資質與天賦係數。
func apply_profile(id: String) -> void:
	var profiles: Dictionary = data["opening_profiles"]
	if not profiles.has(id):
		push_error("GameState: 未知的開局設定 " + id)
		id = data["default_profile"]
	profile_id = id
	var p: Dictionary = profiles[id]
	var tc: Dictionary = data["talent_coef"]
	talent.clear()
	for a in data["attrs"]:
		values["attr." + a] = float(p["attrs"].get(a, 0))
		var c: float = tc["normal"]
		if a in p.get("talent_high", []):
			c = tc["high"]
		elif a in p.get("talent_low", []):
			c = tc["low"]
		talent[a] = c


# --- 鍵規則 -------------------------------------------------------------

func _rule(key: String) -> Dictionary:
	var fixed: Dictionary = data["state_keys"]
	if fixed.has(key):
		return fixed[key]
	var parts := key.split(".")
	for pat in data["dynamic_keys"]:
		var pp: PackedStringArray = pat.split(".")
		if pp.size() != parts.size() and not (pp.size() == 2 and pp[1] == "*" and parts.size() >= 2):
			continue
		var ok := true
		for i in pp.size():
			if pp[i] != "*" and pp[i] != parts[i]:
				ok = false
				break
		if ok:
			return data["dynamic_keys"][pat]
	return {}


func is_known_key(key: String) -> bool:
	return not _rule(key).is_empty() or _virtual(key, true) != null


func _coerce(key: String, v):
	var r := _rule(key)
	match r.get("type", "any"):
		"int":
			var n := int(round(float(_num(v))))
			if r.get("min") != null:
				n = maxi(n, int(r["min"]))
			if r.get("max") != null:
				n = mini(n, int(r["max"]))
			return n
		"float":
			var f := float(_num(v))
			if r.get("min") != null:
				f = maxf(f, float(r["min"]))
			if r.get("max") != null:
				f = minf(f, float(r["max"]))
			return f
		"bool":
			return bool(v)
		_:
			return v


static func _num(v) -> float:
	if v is bool:
		return 1.0 if v else 0.0
	if v is int or v is float:
		return float(v)
	if v == null:
		return 0.0
	return float(str(v))


static func _is_numeric(v) -> bool:
	return v is int or v is float or v is bool


# --- 讀取 ---------------------------------------------------------------

func get_value(key: String):
	if values.has(key):
		return values[key]
	var v = _virtual(key)
	if v != null:
		return v
	var r := _rule(key)
	if r.is_empty():
		push_error("GameState: 未知的狀態鍵 " + key)
		return null
	return r.get("default")


## 衍生鍵；probe=true 時只判斷鍵是否存在（存在回傳非 null）。
func _virtual(key: String, probe := false):
	match key:
		"time.year":
			return Calendar.year_of(values["time.month"])
		"time.season":
			return Calendar.season_of(values["time.month"])
		"time.quarter":
			return Calendar.quarter_of(values["time.month"])
		"time.abs_week":
			return Calendar.absolute_week(values["time.month"], values["time.week"])
		"teach.policy":
			return teach_policy
		"trait.dominant":
			return dominant_traits[0] if dominant_traits.size() > 0 else ""
		"trait.secondary":
			return dominant_traits[1] if dominant_traits.size() > 1 else ""
		"trait.locked":
			return trait_locked
		"bond.stage":
			return bond_stage()
		"inn.policy":
			return inn["policy"]
		"inn.staff":
			return inn["staff"]
	if key.begins_with("inn.facility."):
		return has_facility(key.substr(13))
	if key.begins_with("inn.guest."):
		return key.substr(10) in inn["guests"]
	return null


## 設施已建且未因受損停用。
func has_facility(id: String) -> bool:
	return id in inn["facilities"] and not (id in inn["disabled"])


func bond_stage() -> String:
	var b: int = values["bond.master"]
	var stage := ""
	for s in data["bond"]["stages"]:
		if b >= int(s["min"]):
			stage = s["id"]
	return stage


func attr(name: String) -> float:
	return values["attr." + name]


# --- 寫入 ---------------------------------------------------------------

func _writable(key: String) -> bool:
	if _rule(key).is_empty():
		push_error("GameState: 無法寫入未知或唯讀的鍵 " + key)
		return false
	return true


func set_value(key: String, value) -> void:
	if _writable(key):
		values[key] = _coerce(key, value)


func add_value(key: String, delta) -> void:
	if _writable(key):
		values[key] = _coerce(key, _num(get_value(key)) + _num(delta))


## 套用效果陣列。回傳實際變化 [{key, old, new}]。
func apply_effects(effects: Array) -> Array:
	var changes := []
	for e in effects:
		var key: String = e.get("key", "")
		if not _writable(key):
			continue
		var old = get_value(key)
		match e.get("op", "add"):
			"add":
				var dv = e.get("value", 0)
				if _rule(key).get("type", "any") == "any":
					# 動態旗標：bool/缺值視為 0，int + int 保持 int。
					var base = old if _is_numeric(old) else 0
					if base is bool:
						base = int(base)
					values[key] = base + (int(dv) if dv is bool else dv)
				else:
					values[key] = _coerce(key, _num(old) + _num(dv))
			"set":
				values[key] = _coerce(key, e.get("value"))
			var op:
				push_error("GameState: 未知的效果 op " + str(op))
				continue
		changes.append({"key": key, "old": old, "new": values[key]})
	return changes


# --- 條件 ---------------------------------------------------------------

func check_conditions(conditions: Array) -> bool:
	for c in conditions:
		if not check_condition(c):
			return false
	return true


func check_condition(c: Dictionary) -> bool:
	var v = get_value(c.get("key", ""))
	if v == null:
		return false
	for op in ["gte", "lte", "eq", "neq"]:
		if not c.has(op):
			continue
		var target = c[op]
		var ok: bool
		match op:
			"gte":
				ok = _is_numeric(v) and _is_numeric(target) and _num(v) >= _num(target)
			"lte":
				ok = _is_numeric(v) and _is_numeric(target) and _num(v) <= _num(target)
			"eq":
				ok = _equals(v, target)
			"neq":
				ok = not _equals(v, target)
		if not ok:
			return false
	return true


static func _equals(a, b) -> bool:
	if _is_numeric(a) and _is_numeric(b):
		return is_equal_approx(_num(a), _num(b))
	if (a is String or a is StringName) and (b is String or b is StringName):
		return str(a) == str(b)
	return typeof(a) == typeof(b) and a == b


# --- 存檔 ---------------------------------------------------------------

func to_dict() -> Dictionary:
	return {
		"version": SAVE_VERSION,
		"values": values.duplicate(true),
		"talent": talent.duplicate(),
		"profile_id": profile_id,
		"teach_policy": teach_policy,
		"dominant_traits": dominant_traits.duplicate(),
		"trait_locked": trait_locked,
		"inn": inn.duplicate(true),
		"events": events.duplicate(true),
		"sched": sched.duplicate(true),
		"game_over": game_over,
	}


## 讀回 to_dict() 的結果（可經過 JSON 來回；整數鍵會依規則轉回 int）。
func from_dict(d: Dictionary) -> void:
	values.clear()
	for key in data["state_keys"]:
		values[key] = _coerce(key, data["state_keys"][key]["default"])
	var dv: Dictionary = d.get("values", {})
	for key in dv:
		if not _rule(key).is_empty():
			values[key] = _coerce(key, dv[key])
	talent = d.get("talent", {}).duplicate()
	profile_id = d.get("profile_id", "")
	teach_policy = d.get("teach_policy", data["personality"]["default_policy"])
	dominant_traits = d.get("dominant_traits", []).duplicate()
	trait_locked = d.get("trait_locked", false)
	inn = d.get("inn", inn).duplicate(true)
	inn["staff"] = int(inn.get("staff", 0))
	inn["guests_month"] = int(inn.get("guests_month", 0))
	events = d.get("events", events).duplicate(true)
	events["bond_week"] = int(events.get("bond_week", -100))
	for c in events["cat_last_week"]:
		events["cat_last_week"][c] = int(events["cat_last_week"][c])
	_reset_sched()
	var ds: Dictionary = d.get("sched", {})
	for k in ds:
		sched[k] = ds[k]
	for k in ["weeks_without_guidance", "forced_rest_slots", "quarter_slots", "cook_fame_month"]:
		sched[k] = int(sched[k])
	for dict_key in ["week_counts", "quarter_counts"]:
		var src: Dictionary = sched[dict_key]
		for k in src:
			src[k] = int(src[k])
	game_over = d.get("game_over", false)
