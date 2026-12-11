## 測試替身：依 docs/ARCHITECTURE.md 的 GameState 介面（get_value / apply_effects / check_conditions）。
## 不依賴核心模組的 game_state.gd。
extends RefCounted

const RANGES := {
	"attr.": [0, 100], "state.": [0, 100], "bond.": [0, 100], "favor.": [0, 100], "align.": [0, 100],
}

var values: Dictionary = {}
var log: Array = []
## true 時模仿核心 GameState 的預設值：未寫過的 flag.* 讀作 false、art.*.xp 讀作 0。
var core_defaults := false

func _init(initial: Dictionary = {}, emulate_core_defaults := false) -> void:
	values = initial.duplicate(true)
	core_defaults = emulate_core_defaults

func get_value(key: String):
	if values.has(key):
		return values[key]
	if core_defaults and key.begins_with("flag."):
		return false
	if core_defaults and key.begins_with("art.") and key.ends_with(".xp"):
		return 0.0
	return null

func num(key: String) -> float:
	var v = values.get(key, 0)
	return float(v) if (v is int or v is float) else 0.0

func apply_effects(effects: Array) -> void:
	for e in effects:
		log.append(e)
		var key: String = e["key"]
		if e["op"] == "set":
			values[key] = e["value"]
		elif e["op"] == "add":
			var cur = get_value(key)
			if not (cur is int or cur is float):
				cur = 0
			values[key] = _clamp(key, cur + e["value"])

func check_conditions(conditions: Array) -> bool:
	for c in conditions:
		var v = get_value(c["key"])
		if c.has("gte") and not ((v if v != null else 0) >= c["gte"]):
			return false
		if c.has("lte") and not ((v if v != null else 0) <= c["lte"]):
			return false
		if c.has("eq") and not _eq(v, c["eq"]):
			return false
		if c.has("neq") and _eq(v, c["neq"]):
			return false
	return true

func _eq(v, target) -> bool:
	if v == null:
		v = false if target is bool else 0
	if (v is int or v is float) and (target is int or target is float):
		return is_equal_approx(float(v), float(target))
	return typeof(v) == typeof(target) and v == target

func _clamp(key: String, v):
	for prefix in RANGES:
		if key.begins_with(prefix):
			return clamp(v, RANGES[prefix][0], RANGES[prefix][1])
	if key == "res.silver":
		return max(v, 0)
	return v
