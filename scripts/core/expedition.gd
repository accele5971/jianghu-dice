## 月底闖蕩（docs/design/06_江湖地圖.md）。純邏輯，數值全部來自 data/map.json。
##
## 流程：
##   var exp = Expedition.new(map, state, rng, resolve_fight, run_event)
##   exp.list_locations()                  # 地圖畫面
##   exp.can_start("huangsha_ridge", "")   # {ok, reason}
##   exp.start("huangsha_ridge", "lei_zhenyue")
##   while not exp.is_finished():
##       var opts = exp.get_options()      # 兩條路（類型提示）；第三段首次為頭目／主事件
##       var seg = exp.choose_path(0)      # 結算一段
##       if exp.can_return() and 想回程: exp.return_home()
##   exp.get_summary()
##
## 注入：
##   state          GameState 介面：get_value / apply_effects / check_conditions
##   rng            RandomNumberGenerator（測試固定種子）
##   resolve_fight  Callable(enemy_id: String, context: Dictionary) -> {won: bool, effects: Array}
##                  effects 由本模組交給 GameState。
##   run_event      Callable(event_id: String, context: Dictionary) -> {completed: bool, effects: Array}
##                  （可省略）事件由呼叫端以 InkBridge 執行並自行套用效果；回傳的 effects 只用於記帳。
extends RefCounted

const MAP_PATH := "res://data/map.json"

var map: Dictionary = {}
var state = null
var rng: RandomNumberGenerator = null
var resolve_fight: Callable
var run_event: Callable
## 可選：事件紀錄（id → data/events.json 的紀錄）。有紀錄的江湖事件須條件成立才會被抽到
## （企劃：江湖事件依地點、季節、正邪值抽取）；沒有紀錄的槽位（內容待補）不受限。
var event_records: Dictionary = {}

## 進行中的闖蕩
var phase := "idle" # idle | choosing | finished
var location: Dictionary = {}
var companion: Dictionary = {}
var segment_index := 0
var season := ""
var _options: Array = []
var _assists_left := 0
var _skip_fights_left := 0
var _conflict_fight_pending := false
var _segments: Array = []
var _effects_log: Array = []
var _silver_gained := 0.0
var _encounters: Array = []
var _summary: Dictionary = {}


static func load_map(path := MAP_PATH) -> Dictionary:
	var text := FileAccess.get_file_as_string(path)
	var data = JSON.parse_string(text)
	return data if data is Dictionary else {}


func _init(map_data: Dictionary, game_state, random: RandomNumberGenerator, fight_resolver: Callable, event_runner: Callable = Callable()) -> void:
	map = map_data
	state = game_state
	rng = random
	resolve_fight = fight_resolver
	run_event = event_runner


# --------------------------------------------------------------------------- #
# 查詢（地圖畫面）
# --------------------------------------------------------------------------- #

static func season_for_month(month: int) -> String:
	return ["winter", "spring", "summer", "autumn"][((month - 1) % 12) / 3]


func current_month() -> int:
	return int(_num("time.month", 1))


func get_location(id: String) -> Dictionary:
	for loc in map.get("locations", []):
		if loc["id"] == id:
			return loc
	return {}


func get_companion(id: String) -> Dictionary:
	for c in map.get("companions", []):
		if c["id"] == id:
			return c
	return {}


func get_encounter(id: String) -> Dictionary:
	for e in map.get("encounters", []):
		if e["id"] == id:
			return e
	return {}


## unlock_any：任一組 AND 條件成立即開放；空陣列（鳴劍台）永不開放。
func is_unlocked(loc: Dictionary) -> bool:
	if loc.is_empty() or loc.get("story_only", false):
		return false
	for conds in loc.get("unlock_any", []):
		if _check(conds):
			return true
	return false


func season_mod(loc: Dictionary, s: String) -> Dictionary:
	return loc.get("season_mods", {}).get(s, {})


func effective_risk(loc: Dictionary, s: String = "") -> int:
	if s == "":
		s = season_for_month(current_month())
	var r := int(loc.get("risk", 1)) + int(season_mod(loc, s).get("risk_add", 0))
	return clampi(r, int(map.get("risk_min", 1)), int(map.get("risk_max", 5)))


func recommended_attr(risk: int) -> int:
	var table: Array = map.get("risk_recommended_attr", [20])
	return int(table[clampi(risk - 1, 0, table.size() - 1)])


func has_stable() -> bool:
	return _check(map.get("stable_conditions", []))


func travel_cost(loc: Dictionary) -> int:
	var base := float(map.get("travel_cost", {}).get(loc.get("tier", "near"), 0))
	if has_stable():
		base *= float(map.get("stable_discount", 1.0))
	return int(roundf(base))


## 該月是否改為主線任務（第 9、18–19、31–35 章）。回傳 {location, ink_knot, note} 或 {}。
func story_override(month: int = -1) -> Dictionary:
	if month < 0:
		month = current_month()
	return map.get("story_months", {}).get(str(month), {})


func is_event_seen(event_id: String) -> bool:
	return _flag("flag.seen_" + event_id)


func is_cleared(loc: Dictionary) -> bool:
	return _flag("flag.cleared_" + str(loc.get("id", "")))


## 地圖畫面用：每個地點的顯示資料。險惡度只給星數（企劃：不顯示建議資質數字）。
func list_locations() -> Array:
	var s := season_for_month(current_month())
	var out: Array = []
	for loc in map.get("locations", []):
		var seen := 0
		for ev in loc.get("event_slots", []):
			if is_event_seen(ev):
				seen += 1
		out.append({
			"id": loc["id"], "name": loc["name"], "ring": loc.get("ring", 1),
			"unlocked": is_unlocked(loc), "story_only": loc.get("story_only", false),
			"risk_stars": effective_risk(loc, s), "cost": travel_cost(loc),
			"season_note": season_mod(loc, s).get("note", ""),
			"events_seen": seen, "events_total": loc.get("event_slots", []).size(),
			"cleared": is_cleared(loc), "terrain": loc.get("terrain", ""),
		})
	return out


## 好感達門檻的同行者 id。
func available_companions() -> Array:
	var min_favor := float(map.get("companion_rules", {}).get("min_favor", 40))
	var out: Array = []
	for c in map.get("companions", []):
		if _num(c["favor_key"], 0) >= min_favor:
			out.append(c["id"])
	return out


func can_start(location_id: String, companion_id := "") -> Dictionary:
	if phase == "choosing":
		return {"ok": false, "reason": "running"}
	var loc := get_location(location_id)
	if loc.is_empty():
		return {"ok": false, "reason": "unknown_location"}
	if loc.get("story_only", false):
		return {"ok": false, "reason": "story_only"}
	if not story_override().is_empty():
		return {"ok": false, "reason": "story_month"}
	if not is_unlocked(loc):
		return {"ok": false, "reason": "locked"}
	if _num("state.hp", 100) <= 0:
		return {"ok": false, "reason": "exhausted"}
	if _num("res.silver", 0) < travel_cost(loc):
		return {"ok": false, "reason": "not_enough_silver"}
	if companion_id != "" and not (companion_id in available_companions()):
		return {"ok": false, "reason": "companion_unavailable"}
	return {"ok": true, "reason": ""}


# --------------------------------------------------------------------------- #
# 進行
# --------------------------------------------------------------------------- #

func start(location_id: String, companion_id := "") -> bool:
	if not can_start(location_id, companion_id)["ok"]:
		return false
	location = get_location(location_id)
	companion = get_companion(companion_id) if companion_id != "" else {}
	season = season_for_month(current_month())
	segment_index = 0
	_segments = []
	_effects_log = []
	_encounters = []
	_silver_gained = 0.0
	_summary = {}
	_assists_left = int(map.get("companion_rules", {}).get("assist_per_run", 1)) if not companion.is_empty() else 0
	_skip_fights_left = int(companion.get("specials", {}).get("skip_fights", {}).get(location_id, 0))
	_conflict_fight_pending = location_id in companion.get("conflict_locations", [])
	var cost := travel_cost(location)
	if cost > 0:
		_apply([{"op": "add", "key": "res.silver", "value": -cost}], false)
	phase = "choosing"
	_options = _make_options()
	return true


func is_finished() -> bool:
	return phase == "finished"


func get_options() -> Array:
	return _options.duplicate(true) if phase == "choosing" else []


## 每段結束後可回程（至少走完一段）。
func can_return() -> bool:
	return phase == "choosing" and segment_index > 0


func return_home() -> Dictionary:
	if not can_return():
		return {}
	_finish("returned")
	return get_summary()


func get_summary() -> Dictionary:
	return _summary.duplicate(true)


## 選一條路並結算這一段。回傳這段的紀錄。
func choose_path(index: int) -> Dictionary:
	if phase != "choosing" or index < 0 or index >= _options.size():
		return {}
	var opt: Dictionary = _options[index]
	var seg := {"index": segment_index, "type": opt["type"], "fights": [], "effects": [], "defeated": false}
	_resolve_segment(opt, seg)
	_segments.append(seg)
	if seg["defeated"]:
		_finish("defeated")
	elif segment_index >= int(map.get("segments_per_run", 3)) - 1:
		_finish("completed")
	else:
		segment_index += 1
		_options = _make_options()
	return seg


# --------------------------------------------------------------------------- #
# 路段
# --------------------------------------------------------------------------- #

func _is_final_segment() -> bool:
	return segment_index == int(map.get("segments_per_run", 3)) - 1


func _finale_available() -> bool:
	var f: Dictionary = location.get("finale", {})
	if f.is_empty() or is_cleared(location):
		return false
	if f.get("type") == "boss":
		return str(f.get("enemy_id", "")) != ""
	if f.get("type") == "main_event":
		if str(f.get("event_id", "")) == "":
			return false
		var need := str(f.get("requires_companion", ""))
		return need == "" or companion.get("id", "") == need
	return false


func _unseen_events() -> Array:
	var out: Array = []
	for ev in location.get("event_slots", []):
		if is_event_seen(ev):
			continue
		if event_records.has(ev) and not _check(event_records[ev].get("conditions", [])):
			continue
		out.append(ev)
	return out


func _make_options() -> Array:
	var types_meta: Dictionary = map.get("segment_types", {})
	if _is_final_segment() and _finale_available():
		var f: Dictionary = location["finale"]
		return [{"type": f["type"], "name": "終點", "hint": "頭目" if f["type"] == "boss" else "主事件", "label": "", "finale": true}]
	var weights: Dictionary = location.get("segment_weights", map.get("default_segment_weights", {})).duplicate()
	if _unseen_events().is_empty():
		weights.erase("event")
	var mod := season_mod(location, season)
	var n := int(map.get("paths_per_segment", 2)) + int(mod.get("extra_paths", 0))
	var picked: Array = []
	var pool := weights.duplicate()
	for i in n:
		if pool.is_empty():
			pool = weights.duplicate()
		var t := _weighted_pick(pool)
		if t == "":
			break
		pool.erase(t)
		var label := ""
		if i >= int(map.get("paths_per_segment", 2)):
			label = str(mod.get("extra_path_label", ""))
		var meta: Dictionary = types_meta.get(t, {})
		picked.append({"type": t, "name": meta.get("name", t), "hint": meta.get("hint", ""), "label": label, "finale": false})
	return picked


func _weighted_pick(weights: Dictionary) -> String:
	var keys := weights.keys()
	keys.sort() # 字典順序不影響結果，固定種子可重現
	var total := 0.0
	for k in keys:
		total += maxf(0.0, float(weights[k]))
	if total <= 0.0:
		return ""
	var roll := rng.randf() * total
	for k in keys:
		roll -= maxf(0.0, float(weights[k]))
		if roll < 0.0:
			return k
	return keys[keys.size() - 1]


func _resolve_segment(opt: Dictionary, seg: Dictionary) -> void:
	var mod := season_mod(location, season)
	# 季節：每段行程氣血變化（赤崖谷夏季酷熱）
	if mod.has("hp_per_segment"):
		_apply_seg(seg, [{"op": "add", "key": "state.hp", "value": mod["hp_per_segment"]}])
		if _hp_zero():
			seg["defeated"] = true
			return
	# 額外過招：帶著與當地衝突的同行者（第一段一次）、赤崖谷俠義值高時每段一場
	var extra := 0
	if _conflict_fight_pending:
		extra += 1
		_conflict_fight_pending = false
	if location.has("extra_fight_conditions") and _check(location["extra_fight_conditions"]):
		extra += 1
	for i in extra:
		if not _do_fight(_random_enemy(), seg, {"extra": true}):
			seg["defeated"] = true
			return
	match opt["type"]:
		"fight":
			if not _do_fight(_random_enemy(), seg, {}):
				seg["defeated"] = true
				return
		"boss":
			var f: Dictionary = location["finale"]
			if _do_fight(f["enemy_id"], seg, {"is_boss": true}):
				_apply_seg(seg, f.get("clear_effects", []))
				_apply_seg(seg, [{"op": "set", "key": "flag.cleared_" + location["id"], "value": true}])
				seg["cleared"] = true
			else:
				seg["defeated"] = true
				return
		"event":
			var pool := _unseen_events()
			var ev: String = pool[rng.randi_range(0, pool.size() - 1)]
			_do_event(ev, seg, false)
		"main_event":
			if _do_event(location["finale"]["event_id"], seg, true):
				_apply_seg(seg, location["finale"].get("clear_effects", []))
				_apply_seg(seg, [{"op": "set", "key": "flag.cleared_" + location["id"], "value": true}])
				seg["cleared"] = true
		"explore":
			_do_explore(seg)
		"rest":
			_do_rest(seg)
	if _hp_zero():
		seg["defeated"] = true


func _random_enemy() -> String:
	var enemies: Array = location.get("enemies", [])
	if enemies.is_empty():
		return ""
	return enemies[rng.randi_range(0, enemies.size() - 1)]


## 回傳是否勝出（被略過的過招視為通過，但沒有收穫）。
func _do_fight(enemy_id: String, seg: Dictionary, extra_ctx: Dictionary) -> bool:
	var is_boss: bool = extra_ctx.get("is_boss", false)
	if _skip_fights_left > 0 and not is_boss:
		_skip_fights_left -= 1
		seg["fights"].append({"enemy_id": enemy_id, "skipped": true, "won": true})
		return true
	var risk := effective_risk(location, season)
	var ctx := {
		"location_id": location["id"], "risk": risk, "recommended_attr": recommended_attr(risk),
		"season": season, "segment": segment_index, "is_boss": is_boss,
		"extra": extra_ctx.get("extra", false), "assist": {},
	}
	if _assists_left > 0 and companion.get("assist", {}).get("style", "none") != "none":
		ctx["assist"] = companion["assist"].duplicate()
		ctx["assist"]["companion"] = companion["id"]
	var result: Dictionary = resolve_fight.call(enemy_id, ctx) if resolve_fight.is_valid() else {"won": false, "effects": []}
	if not ctx["assist"].is_empty() and result.get("assist_used", true):
		_assists_left -= 1
	var won := bool(result.get("won", false))
	seg["fights"].append({"enemy_id": enemy_id, "won": won, "is_boss": is_boss, "assisted": not ctx["assist"].is_empty()})
	_apply_seg(seg, result.get("effects", []))
	if won:
		_apply_seg(seg, map.get("fight_win_effects", []))
		if not is_boss:
			_apply_seg(seg, [_silver_reward("fight_silver")])
	return won and not _hp_zero()


## 回傳事件是否完成。
func _do_event(event_id: String, seg: Dictionary, is_main: bool) -> bool:
	var ctx := {"location_id": location["id"], "season": season, "segment": segment_index,
		"companion": companion.get("id", ""), "is_main": is_main}
	var result: Dictionary = {"completed": true, "effects": [], "pending": true}
	if run_event.is_valid():
		result = run_event.call(event_id, ctx)
	seg["event_id"] = event_id
	seg["event_pending"] = result.get("pending", false)
	# 事件效果已由呼叫端（InkBridge）套用，這裡只記帳。
	_record(seg, result.get("effects", []))
	_apply_seg(seg, [{"op": "set", "key": "flag.seen_" + event_id, "value": true}])
	return bool(result.get("completed", true))


func explore_score() -> float:
	var cfg: Dictionary = map.get("explore_check", {})
	var best := 0.0
	for key in cfg.get("attrs", ["attr.agility"]):
		best = maxf(best, _num(key, 0))
	var bonus := 0.0
	for lb in cfg.get("lightness_bonus", []):
		if _check(lb.get("conditions", [])):
			bonus = maxf(bonus, float(lb.get("bonus", 0)))
	best += bonus
	best += float(companion.get("specials", {}).get("explore_bonus", 0))
	return best


func _do_explore(seg: Dictionary) -> void:
	var threshold := recommended_attr(effective_risk(location, season))
	var success := explore_score() >= threshold
	seg["explore_success"] = success
	if success:
		_apply_seg(seg, [_silver_reward("explore_silver")])
		var herb_mult := int(companion.get("specials", {}).get("herb_multiplier", 1))
		for item in location.get("rewards", {}).get("explore_items", []):
			if rng.randf() < float(item.get("chance", 1.0)):
				var v = item.get("value", 1) * (herb_mult if item.get("herb", false) else 1)
				_apply_seg(seg, [{"op": "add", "key": item["key"], "value": v}])
		for drop in location.get("rewards", {}).get("manual_drops", []):
			var key := "flag.manual_" + str(drop["art"])
			if not _flag(key) and rng.randf() < float(drop.get("chance", 0)):
				_apply_seg(seg, [{"op": "set", "key": key, "value": true}])
	_roll_encounter("explore", seg)


func _do_rest(seg: Dictionary) -> void:
	var mult := float(map.get("season_effects", {}).get(season, {}).get("rest_multiplier", 1.0))
	var effs: Array = []
	for e in map.get("rest_effects", []):
		var copy: Dictionary = e.duplicate()
		copy["value"] = e["value"] * mult
		effs.append(copy)
	_apply_seg(seg, effs)


# --------------------------------------------------------------------------- #
# 奇遇
# --------------------------------------------------------------------------- #

## 某類路段的奇遇機率（企劃：3%，探索路段加倍，且只出現在探索路段）。
func encounter_chance(segment_type: String) -> float:
	var rules: Dictionary = map.get("encounter_rules", {})
	if not (segment_type in rules.get("allowed_segment_types", [])):
		return 0.0
	return float(rules.get("base_chance", 0.0)) * float(rules.get("segment_multiplier", {}).get(segment_type, 1.0))


## 此地此季此刻條件成立、尚未遇過的奇遇。
func eligible_encounters() -> Array:
	var out: Array = []
	for e in map.get("encounters", []):
		if e.has("todo"):
			continue
		if not (location.get("id", "") in e.get("locations", [])):
			continue
		if str(e.get("season", "")) != "" and e["season"] != season:
			continue
		if _flag("flag.seen_" + e["id"]):
			continue
		var need := str(e.get("requires_companion", ""))
		if need != "" and companion.get("id", "") != need:
			continue
		if not _check(e.get("conditions", [])):
			continue
		out.append(e)
	return out


func _roll_encounter(segment_type: String, seg: Dictionary) -> void:
	var chance := encounter_chance(segment_type)
	if chance <= 0.0:
		return
	var pool := eligible_encounters()
	if pool.is_empty():
		return
	if rng.randf() >= chance:
		return
	var e: Dictionary = pool[rng.randi_range(0, pool.size() - 1)]
	_apply_seg(seg, e.get("effects", []))
	_apply_seg(seg, [{"op": "set", "key": "flag.seen_" + e["id"], "value": true}])
	seg["encounter"] = e["id"]
	_encounters.append(e["id"])


# --------------------------------------------------------------------------- #
# 結算
# --------------------------------------------------------------------------- #

func _finish(outcome: String) -> void:
	phase = "finished"
	var lost := 0
	var injured := false
	if outcome == "defeated":
		var d: Dictionary = map.get("defeat", {})
		var keep := floorf(_silver_gained * float(d.get("silver_gain_multiplier", 0.5)))
		lost = int(_silver_gained - keep)
		if lost > 0:
			_apply([{"op": "add", "key": "res.silver", "value": -lost}], false)
		_apply(d.get("injury_effects", []), false)
		injured = true
		if _check(d.get("kind_master_conditions", [{"key": "_never_", "eq": true}])):
			_apply(d.get("kind_master_effects", []), false)
	if not companion.is_empty():
		var add := float(map.get("companion_rules", {}).get("after_run_effects_favor_add", 0))
		if add != 0.0:
			_apply([{"op": "add", "key": companion["favor_key"], "value": add}], false)
	_apply([{"op": "set", "key": "flag.visited_" + location["id"], "value": true}], false)
	_options = []
	_summary = {
		"location_id": location["id"], "outcome": outcome, "season": season,
		"companion": companion.get("id", ""), "segments": _segments.duplicate(true),
		"silver_gained": int(_silver_gained), "silver_lost": lost, "injured": injured,
		"encounters": _encounters.duplicate(), "effects": _effects_log.duplicate(true),
		# 師父依教導方針的評語：內容待補（Ink knot 名稱建議）
		"comment_knot": "exp_comment_" + outcome,
	}


# --------------------------------------------------------------------------- #
# 狀態存取
# --------------------------------------------------------------------------- #

func _silver_reward(kind: String) -> Dictionary:
	var table: Array = map.get("reward_by_risk", [])
	var row: Dictionary = table[clampi(effective_risk(location, season) - 1, 0, table.size() - 1)] if not table.is_empty() else {}
	var span: Array = row.get(kind, [0, 0])
	var v := float(rng.randi_range(int(span[0]), int(span[1]))) * float(location.get("silver_multiplier", 1.0))
	return {"op": "add", "key": "res.silver", "value": int(roundf(v))}


func _apply_seg(seg: Dictionary, effects: Array) -> void:
	if effects.is_empty():
		return
	seg["effects"].append_array(effects)
	_apply(effects, true)


## 已套用（由別處套用）的效果只記帳。
func _record(seg: Dictionary, effects: Array) -> void:
	seg["effects"].append_array(effects)
	_effects_log.append_array(effects)
	_count_silver(effects)


func _apply(effects: Array, count_gain: bool) -> void:
	if effects.is_empty():
		return
	state.apply_effects(effects)
	_effects_log.append_array(effects)
	if count_gain:
		_count_silver(effects)


func _count_silver(effects: Array) -> void:
	for e in effects:
		if e.get("key") == "res.silver" and e.get("op") == "add" and float(e.get("value", 0)) > 0:
			_silver_gained += float(e["value"])


func _hp_zero() -> bool:
	return _num("state.hp", 100) <= 0


func _check(conds: Array) -> bool:
	if conds.is_empty():
		return true
	return state.check_conditions(conds)


func _num(key: String, default_value: float) -> float:
	var v = state.get_value(key)
	if v is int or v is float:
		return float(v)
	return default_value


func _flag(key: String) -> bool:
	var v = state.get_value(key)
	if v is bool:
		return v
	if v is int or v is float:
		return v != 0
	return false
