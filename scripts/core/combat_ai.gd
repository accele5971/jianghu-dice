## 過招 AI：對手出招（陣營偏好 + 隨機）與模擬用的玩家方策略。
## 全部是靜態函式；combat 參數為 combat.gd 的實例（不在此 preload，避免循環參照）。
##
## 玩家方策略（player_action 的 policy 參數）：
##   "reader"  讀得清楚時出克制招；描寫模糊時隨意出招（企劃「讀對招」的一方）
##   "faction" 同 reader，但模糊時依對手陣營偏好猜（企劃「靠門派與出招習慣來猜」）
##   "random"  一律隨意出招（企劃「未讀招隨意出手」）
## 策略都不會主動「點到為止」，除非 combat.options.policy_spare 為 true。
extends RefCounted

const CLASS_IDS := ["gang", "rou", "kuai"]

## 對手選招：偏好類別的權重為 enemies.json ai.preference_weight，其餘兩類平分；無偏好時三類均等。
## 頭目氣血過半後 fighter.prefer 會被 combat 改成 shift.prefer。
static func choose_enemy_action(combat, side: String) -> Dictionary:
	var f: Dictionary = combat.fighters[side]
	var usable: Array = combat.affordable_moves(side)
	if usable.is_empty():
		return {"guard": true}
	var by_class := _group_by_class(usable)
	var pref := str(f.get("prefer", ""))
	var w := float(combat.arts.enemy_data.get("ai", {}).get("preference_weight", 0.6))
	var keys: Array = []
	var weights: Array = []
	for c in CLASS_IDS:
		if not by_class.has(c):
			continue
		keys.append(c)
		if pref == "":
			weights.append(1.0)
		elif c == pref:
			weights.append(w)
		else:
			weights.append((1.0 - w) / 2.0)
	var cls: String = keys[_weighted_index(combat.rng, weights)]
	return _best_of(combat, side, by_class[cls], "", cls)

static func player_action(policy: String, view: Dictionary, combat, side: String = "a") -> Dictionary:
	if view.get("can_spare", false) and combat.options.get("policy_spare", false):
		return {"spare": true}
	var action: Dictionary
	match policy:
		"random":
			action = _random_move(combat, side)
		"faction":
			if view.get("clear", false):
				action = _counter_move(combat, side, str(view.get("opponent_class", "")))
			elif str(view.get("opponent_style", "")) != "":
				action = _counter_move(combat, side, str(view.get("opponent_style", "")))
			else:
				action = _random_move(combat, side)
		_:
			if view.get("clear", false):
				action = _counter_move(combat, side, str(view.get("opponent_class", "")))
			else:
				action = _random_move(combat, side)
	_maybe_assist(policy, view, combat, side, action)
	return action

## 隨意出手：在付得起的招式涵蓋的類別中均勻抽一類，再出該類預估傷害最高的一招；全都付不起時守勢。
## （先抽類別再挑招，與對手 AI 的選法對稱，鏡像對戰才公平。）
static func _random_move(combat, side: String) -> Dictionary:
	var usable: Array = combat.affordable_moves(side)
	if usable.is_empty():
		return {"guard": true}
	var by_class := _group_by_class(usable)
	var keys: Array = []
	for c in CLASS_IDS:
		if by_class.has(c):
			keys.append(c)
	var cls: String = keys[combat.rng.randi_range(0, keys.size() - 1)]
	return _best_of(combat, side, by_class[cls], "", cls)

static func _group_by_class(usable: Array) -> Dictionary:
	var by_class := {}
	for m in usable:
		var classes: Array = CLASS_IDS if m["class"] == "any" else [m["class"]]
		for c in classes:
			if not by_class.has(c):
				by_class[c] = []
			by_class[c].append(m)
	return by_class

## 針對 opp_class 出招：優先克制類別中預估傷害最高的；其次同類；再不然守勢（不送上門被克）。
## opp_class 為 "guard" 時出預估傷害最高的一招。
static func _counter_move(combat, side: String, opp_class: String) -> Dictionary:
	var usable: Array = combat.affordable_moves(side)
	if usable.is_empty():
		return {"guard": true}
	if opp_class == "guard" or opp_class == "":
		return _best_of(combat, side, usable, "", "")
	var target: String = combat.arts.counter_of(opp_class)
	var counters: Array = []
	var sames: Array = []
	for m in usable:
		if m["class"] == target or m["class"] == "any":
			counters.append(m)
		elif m["class"] == opp_class or m.get("variant", false):
			sames.append(m)
	if not counters.is_empty():
		return _best_of(combat, side, counters, opp_class, target)
	if not sames.is_empty():
		return _best_of(combat, side, sames, opp_class, "")
	return {"guard": true}

static func _best_of(combat, side: String, moves: Array, opp_class: String, any_class: String) -> Dictionary:
	var best: Dictionary = {}
	var best_dmg := -1.0
	for m in moves:
		var cls: String = m["class"]
		if cls == "any":
			cls = any_class if any_class != "" else "gang"
		var d: float = combat.estimate_damage(side, m["full_id"], opp_class, cls)
		if d > best_dmg:
			best_dmg = d
			best = m
	var action := {"move": best["full_id"]}
	if best["class"] == "any":
		action["class"] = any_class if any_class != "" else "gang"
	return action

static func _maybe_assist(policy: String, view: Dictionary, combat, side: String, action: Dictionary) -> void:
	if not view.get("can_assist", false):
		return
	var comp: Dictionary = combat.arts.get_companion(str(view.get("companion", "")))
	if comp.get("assist", "none") == "heal":
		if float(view.get("hp", 100)) <= float(view.get("max_hp", 100)) * 0.5:
			action["assist"] = true
		return
	if policy == "random":
		if combat.rng.randf() < 0.3:
			action["assist"] = true
		return
	if view.get("clear", false) and combat.arts.beats(str(comp.get("class", "")), str(view.get("opponent_class", ""))):
		action["assist"] = true
	elif float(view.get("hp", 100)) <= float(view.get("max_hp", 100)) * 0.4:
		action["assist"] = true  # 危急時不再等時機

static func _weighted_index(rng: RandomNumberGenerator, weights: Array) -> int:
	var total := 0.0
	for w in weights:
		total += float(w)
	var r := rng.randf() * total
	for i in weights.size():
		r -= float(weights[i])
		if r < 0.0:
			return i
	return weights.size() - 1
