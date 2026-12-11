## 過招（回合制、剛柔快相剋）。純邏輯，不依賴 GameState、Node 或 UI。
##
## 逐回合（介面用）：
##   var c = Combat.new(arts, rng)          # arts = MartialArts.load_default()，rng = 注入的 RandomNumberGenerator
##   c.start(player_fighter, enemy_fighter, {"allow_spare": true})
##   while not c.is_over():
##       var view = c.begin_round()          # 對手已暗中選招；view.text 為起勢描寫（清楚或模糊）
##       c.resolve_round({"move": "hanzhou_sword.hanjiang_dianxue"})   # 或 {"guard": true} / {"spare": true} / {"yield": true}
##                                                                     # 可加 "assist": true（同行者出手一次）、"class": "gang"（天機劍譜）
##   var result = c.get_result()
##
## 一次打完（闖蕩自動結算、模擬）：
##   var result = c.run_auto(player_fighter, enemy_fighter, "reader")   # 策略見 combat_ai.gd，也可傳 Callable(view, combat) -> action
##
## fighter 字典由 martial_arts.gd 的 make_player_fighter() / make_enemy_fighter() 產生，欄位見 docs/dev/combat.md。
## 結果字典見 get_result()。side "a" 為玩家方（讀招的一方），"b" 為對手。
extends RefCounted

const MartialArts = preload("res://scripts/core/martial_arts.gd")
const CombatAI = preload("res://scripts/core/combat_ai.gd")

var arts
var rng: RandomNumberGenerator
var fighters := {"a": {}, "b": {}}
var status := {"a": {}, "b": {}}
var options := {}
var round_no := 0
var over := false
var winner := ""
var outcome := ""
var lines: Array[String] = []
var history: Array = []
var xp_gains := {"a": {}, "b": {}}
var evil_uses := {"a": 0, "b": 0}
var assist_used := {"a": false, "b": false}
var boss_shifted := false
var _pending := {}

func _init(p_arts, p_rng: RandomNumberGenerator = null) -> void:
	arts = p_arts
	rng = p_rng if p_rng != null else RandomNumberGenerator.new()

# ================================================================ 流程

## options：
##   allow_spare (true)       是否允許「點到為止」
##   max_rounds              回合上限（缺省 martial_arts.json combat.max_rounds）
##   initiative_jitter       先手判定的隨機幅度（缺省 combat.initiative.jitter；測試可設 0）
##   b_policy ("ai")         對手方策略："ai"（陣營偏好）、combat_ai 的玩家策略名，或 Callable(view, combat) -> action（劇情戰腳本、測試）
##   policy_spare (false)    模擬策略佔上風時是否點到為止
func start(a: Dictionary, b: Dictionary, opts: Dictionary = {}) -> void:
	fighters = {"a": a.duplicate(true), "b": b.duplicate(true)}
	status = {"a": _empty_status(), "b": _empty_status()}
	options = opts.duplicate(true)
	round_no = 0
	over = false
	winner = ""
	outcome = ""
	lines = []
	history = []
	xp_gains = {"a": {}, "b": {}}
	evil_uses = {"a": 0, "b": 0}
	assist_used = {"a": false, "b": false}
	boss_shifted = false
	_pending = {}
	for s in ["a", "b"]:
		if int(fighters[s].get("hp", 0)) <= 0:
			_finish(_other(s), "ko")

func is_over() -> bool:
	return over

## 開始新回合：擲先手、對手選招、為玩家方產生起勢描寫。回傳 view（見 _make_view）。
func begin_round() -> Dictionary:
	if over:
		return {}
	round_no += 1
	var first := _roll_initiative()
	_pending = {"first": first}
	var b_policy = options.get("b_policy", "ai")
	var b_action: Dictionary
	if b_policy is Callable:
		b_action = b_policy.call(_make_view("b", {}), self)
	elif str(b_policy) == "ai":
		b_action = CombatAI.choose_enemy_action(self, "b")
	else:
		b_action = CombatAI.player_action(str(b_policy), _make_view("b", {}), self, "b")
	_pending["b_action"] = b_action
	var tele := _telegraph("a", b_action)
	_pending["telegraph"] = tele
	var view := _make_view("a", tele)
	_pending["view"] = view
	return view

## 結算本回合。action_a 見檔頭說明；不合法或內力不足的招式視為守勢。回傳本回合摘要。
func resolve_round(action_a: Dictionary) -> Dictionary:
	if over or _pending.is_empty():
		return {}
	var actions := {"a": _sanitize("a", action_a), "b": _sanitize("b", _pending["b_action"])}
	var first: String = _pending["first"]
	var rl: Array[String] = []
	rl.append(str(_pending["telegraph"].get("text", "")))
	var summary := {"round": round_no, "first": first, "actions": actions, "damage": {"a": 0, "b": 0},
		"classes": {}, "relation": "", "clear": _pending["telegraph"].get("clear", false)}

	# 認輸／點到為止：在交手前結束
	for s in ["a", "b"]:
		if actions[s].get("yield", false):
			rl.append(_fmt(arts.generic_text("yield"), fighters[s], fighters[_other(s)]))
			_finish(_other(s), "yield")
			return _close_round(rl, summary)
		if actions[s].get("spare", false):
			if _can_spare(s):
				rl.append(_fmt(arts.generic_text("spare"), fighters[s], fighters[_other(s)]))
				_finish(s, "spared")
				return _close_round(rl, summary)
			actions[s] = {"guard": true}

	# 類別、內力消耗、熟練經驗、邪派計數
	var inner_pre := {"a": float(fighters["a"]["inner"]), "b": float(fighters["b"]["inner"])}
	var mv := {"a": {}, "b": {}}
	var cls := {"a": "", "b": ""}
	for s in ["a", "b"]:
		if actions[s].get("guard", false):
			continue
		var m: Dictionary = arts.get_move(actions[s]["move"])
		mv[s] = m
		cls[s] = _action_class(actions[s], m)
		fighters[s]["inner"] = float(fighters[s]["inner"]) - float(m.get("cost", 0))
		_record_use(s, m)
	# 變招：將被克制時，同一回合轉成與對手同類
	for s in ["a", "b"]:
		var o := _other(s)
		if mv[s].get("variant", false) and arts.beats(cls[o], cls[s]):
			cls[s] = cls[o]
			rl.append(_fmt(arts.generic_text("variant_switch"), fighters[s], fighters[o]))
	summary["classes"] = cls.duplicate()
	summary["relation"] = arts.relation(cls["a"], cls["b"])

	# 依先手順序出手；同行者在其主人出手後支援
	for s in [first, _other(first)]:
		if over:
			break
		var o := _other(s)
		if not actions[s].get("guard", false):
			summary["damage"][s] += _strike(s, mv, cls, actions, inner_pre, first, rl)
			if int(fighters[o]["hp"]) <= 0:
				_finish(s, "ko")
				break
		if actions[s].get("assist", false) and _can_assist(s):
			summary["damage"][s] += _do_assist(s, cls, actions, rl)
			if int(fighters[o]["hp"]) <= 0:
				_finish(s, "ko")
				break

	if not over:
		for s in ["a", "b"]:
			if actions[s].get("guard", false):
				var f: Dictionary = fighters[s]
				f["inner"] = minf(float(f["max_inner"]), float(f["inner"]) + float(f["guard_restore"]))
				if s == "a":
					rl.append(_fmt(arts.generic_text("guard_result"), f, fighters[_other(s)]))
		_end_of_round(rl)
	return _close_round(rl, summary)

## 以策略自動打完一場。a_policy 為 combat_ai 策略名或 Callable(view, combat) -> action。
func run_auto(a: Dictionary, b: Dictionary, a_policy = "reader", opts: Dictionary = {}) -> Dictionary:
	start(a, b, opts)
	while not over:
		var view := begin_round()
		var action: Dictionary
		if a_policy is Callable:
			action = a_policy.call(view, self)
		else:
			action = CombatAI.player_action(str(a_policy), view, self, "a")
		resolve_round(action)
	return get_result()

## 結果字典：
##   winner "a"/"b"/"draw"、won（玩家方是否勝出，給 expedition.gd 的 resolve_fight 用）、outcome "ko"/"spared"/"yield"/"timeout"、rounds、log（字串陣列）、history（每回合摘要）、
##   xp_gains {art_id: xp}（玩家方）、effects（ARCHITECTURE.md 效果格式，交給 GameState.apply_effects）、
##   hp {"a","b"}、assist_used、evil_uses、spared、boss_shifted、enemy_id、enemy_faction、arts_used
func get_result() -> Dictionary:
	var effects: Array = []
	var a: Dictionary = fighters["a"]
	for art_id in xp_gains["a"]:
		if art_id == "foe":
			continue
		effects.append({"op": "add", "key": "art.%s.xp" % art_id, "value": xp_gains["a"][art_id]})
	var evil_cfg: Dictionary = arts.combat_param("evil", {})
	if int(evil_uses["a"]) > 0:
		effects.append({"op": "add", "key": "align.evil", "value": int(evil_uses["a"]) * int(evil_cfg.get("per_use", 1))})
		var flag := str(evil_cfg.get("first_use_flag", ""))
		if flag != "":
			effects.append({"op": "set", "key": flag, "value": true})
	if outcome == "spared" and winner == "a":
		effects.append({"op": "add", "key": "align.chivalry", "value": int(arts.combat_param("spare", {}).get("chivalry", 2))})
	if a.get("is_player", false):
		effects.append({"op": "set", "key": "state.hp", "value": maxi(0, int(a["hp"]))})
	return {
		"winner": winner, "won": winner == "a", "outcome": outcome, "rounds": round_no,
		"log": lines.duplicate(), "history": history.duplicate(true),
		"xp_gains": xp_gains["a"].duplicate(), "effects": effects,
		"hp": {"a": maxi(0, int(a["hp"])), "b": maxi(0, int(fighters["b"]["hp"]))},
		"assist_used": assist_used["a"], "evil_uses": evil_uses["a"],
		"spared": outcome == "spared", "boss_shifted": boss_shifted,
		"enemy_id": str(fighters["b"].get("id", "")), "enemy_faction": str(fighters["b"].get("faction", "")),
		"arts_used": xp_gains["a"].keys(),
	}

# ================================================================ 規則（公開以便測試與策略使用）

## 讀招清楚的機率：天機算 → 1；否則
##   clamp(base + per_insight × 讀招者悟性 + per_insight_diff × (讀招者悟性 − 對手悟性), min, max)
func clarity_chance(reader: Dictionary, opponent: Dictionary) -> float:
	if reader.get("always_clear", false):
		return 1.0
	var cfg: Dictionary = arts.combat_param("clarity", {})
	var mine := float(reader["attrs"].get("attr.insight", 0))
	var diff := mine - float(opponent["attrs"].get("attr.insight", 0))
	var p := float(cfg.get("base", 0.1)) + float(cfg.get("per_insight", 0.0)) * mine + float(cfg.get("per_insight_diff", 0.0)) * diff
	return clampf(p, float(cfg.get("min", 0.1)), float(cfg.get("max", 0.95)))

## 先手值：(身法 + 輕功加成) × (1 − 先手減益)。
func initiative_score(side: String) -> float:
	var f: Dictionary = fighters[side]
	var base := float(f["attrs"].get("attr.agility", 0)) + float(f.get("initiative_bonus", 0))
	return base * (1.0 - float(status[side].get("init_down", 0.0)))

func affordable_moves(side: String) -> Array:
	var out: Array = []
	var f: Dictionary = fighters[side]
	for mid in f.get("moves", []):
		var m: Dictionary = arts.get_move(str(mid))
		if not m.is_empty() and float(m.get("cost", 0)) <= float(f["inner"]):
			out.append(m)
	return out

## 熟練度係數：對手用 prof_override，玩家方依 art_xp。
func proficiency_for(side: String, art_id: String) -> float:
	var f: Dictionary = fighters[side]
	if float(f.get("prof_override", -1.0)) >= 0.0:
		return float(f["prof_override"])
	if art_id == "foe":
		return 1.0
	return arts.proficiency_coef(float(f.get("art_xp", {}).get(art_id, 0)))

## 不含隨機、守勢、內力比較的預估傷害（策略用）。
func estimate_damage(side: String, move_id: String, opp_class: String, cls_override: String = "") -> float:
	var m: Dictionary = arts.get_move(move_id)
	if m.is_empty():
		return 0.0
	var cls := cls_override if cls_override != "" else str(m["class"])
	var coef: float = arts.counter_coef(cls, opp_class)
	var f: Dictionary = fighters[side]
	var attr := float(f["attrs"].get(arts.class_attr(cls), 0))
	return MartialArts.damage_formula(float(m["power"]), attr, coef, proficiency_for(side, m["art_id"]), _power_mult(side, m))

func fighter(side: String) -> Dictionary:
	return fighters[side]

# ================================================================ 內部

func _empty_status() -> Dictionary:
	return {"poison": {}, "internal": {}, "init_down": 0.0, "subdued": 0}

func _other(s: String) -> String:
	return "b" if s == "a" else "a"

func _roll_initiative() -> String:
	var jitter := float(options.get("initiative_jitter", arts.combat_param("initiative", {}).get("jitter", 10.0)))
	var sa := initiative_score("a") + (rng.randf_range(0.0, jitter) if jitter > 0.0 else 0.0)
	var sb := initiative_score("b") + (rng.randf_range(0.0, jitter) if jitter > 0.0 else 0.0)
	status["a"]["init_down"] = 0.0
	status["b"]["init_down"] = 0.0
	if sa > sb:
		return "a"
	if sb > sa:
		return "b"
	return "a" if rng.randi_range(0, 1) == 0 else "b"

func _telegraph(reader_side: String, opp_action: Dictionary) -> Dictionary:
	var reader: Dictionary = fighters[reader_side]
	var opp: Dictionary = fighters[_other(reader_side)]
	var clear: bool = reader.get("always_clear", false) or rng.randf() < clarity_chance(reader, opp)
	var key := "clear" if clear else "vague"
	var text := ""
	var cls := ""
	var move_name := ""
	if opp_action.get("guard", false):
		cls = "guard"
		text = arts.generic_text("guard_" + key)
	else:
		var m: Dictionary = arts.get_move(str(opp_action.get("move", "")))
		cls = _action_class(opp_action, m)
		move_name = str(m.get("name", ""))
		text = str(m.get("text", {}).get(key, ""))
		if text == "":
			text = arts.generic_text(cls + "_" + key)
	return {"clear": clear, "text": _fmt(text, opp, reader),
		"opponent_class": cls if clear else "", "opponent_move_name": move_name if clear else ""}

func _make_view(side: String, tele: Dictionary) -> Dictionary:
	var f: Dictionary = fighters[side]
	var o: Dictionary = fighters[_other(side)]
	var moves: Array = []
	for mid in f.get("moves", []):
		var m: Dictionary = arts.get_move(str(mid))
		if m.is_empty():
			continue
		moves.append({"id": m["full_id"], "name": m.get("name", ""), "class": m["class"],
			"class_name": arts.class_name_zh(m["class"]), "power": m.get("power", 0), "cost": m.get("cost", 0),
			"variant": m.get("variant", false), "affordable": float(m.get("cost", 0)) <= float(f["inner"])})
	return {
		"round": round_no, "side": side, "first": _pending.get("first", "") == side,
		"clear": tele.get("clear", false), "text": tele.get("text", ""),
		"opponent_class": tele.get("opponent_class", ""), "opponent_move_name": tele.get("opponent_move_name", ""),
		"opponent_name": o.get("name", ""), "opponent_style": o.get("base_prefer", ""), "opponent_faction": o.get("faction", ""),
		"moves": moves, "can_guard": true, "can_spare": _can_spare(side), "can_assist": _can_assist(side),
		"companion": f.get("companion", ""),
		"hp": f["hp"], "max_hp": f["max_hp"], "inner": f["inner"], "max_inner": f["max_inner"],
		"opponent_hp": o["hp"], "opponent_max_hp": o["max_hp"],
	}

func _sanitize(side: String, action: Dictionary) -> Dictionary:
	var out := action.duplicate()
	if out.get("guard", false) or out.get("spare", false) or out.get("yield", false):
		return out
	var mid := str(out.get("move", ""))
	var m: Dictionary = arts.get_move(mid)
	if m.is_empty() or not (mid in fighters[side].get("moves", [])) or float(m.get("cost", 0)) > float(fighters[side]["inner"]):
		return {"guard": true, "assist": out.get("assist", false)}
	return out

func _action_class(action: Dictionary, m: Dictionary) -> String:
	var c := str(m.get("class", ""))
	if c == "any":
		var chosen := str(action.get("class", ""))
		return chosen if chosen in MartialArts.CLASS_IDS else "gang"
	return c

func _record_use(s: String, m: Dictionary) -> void:
	var art_id := str(m.get("art_id", ""))
	var xp := int(arts.combat_param("xp_per_use", 3))
	xp_gains[s][art_id] = int(xp_gains[s].get(art_id, 0)) + xp
	if art_id != "foe" and arts.get_art(art_id).get("evil", false):
		evil_uses[s] += 1

## 招式所屬武學的特效（art special）與招式本身的 effect 合併。
func _effects_of(m: Dictionary) -> Dictionary:
	var out := {}
	if str(m.get("art_id", "")) != "foe":
		out = arts.get_art(m["art_id"]).get("special", {}).duplicate(true)
	for k in m.get("effect", {}):
		out[k] = m["effect"][k]
	return out

func _power_mult(side: String, m: Dictionary) -> float:
	var f: Dictionary = fighters[side]
	var mult := float(f.get("power_mult", 1.0)) * float(_effects_of(m).get("power_mult", 1.0))
	if str(m.get("art_id", "")) != "foe":
		var weapon := str(arts.get_art(m["art_id"]).get("weapon", ""))
		mult *= float(f.get("weapon_mult", {}).get(weapon, 1.0))
	return mult

func _strike(s: String, mv: Dictionary, cls: Dictionary, actions: Dictionary, inner_pre: Dictionary, first: String, rl: Array[String]) -> int:
	var o := _other(s)
	var att: Dictionary = fighters[s]
	var de: Dictionary = fighters[o]
	var m: Dictionary = mv[s]
	var fx := _effects_of(m)
	var my_cls: String = cls[s]
	var their_cls: String = cls[o]
	var rel: String = arts.relation(my_cls, their_cls)
	var c: Dictionary = arts.data.get("combat", {})
	var coef: float = arts.counter_coef(my_cls, their_cls, inner_pre[s], inner_pre[o])
	var extra := _power_mult(s, m)
	if rel == "same" and s == first:
		extra *= float(c.get("same_class_initiative_mult", 1.1))
	var guarding: bool = actions[o].get("guard", false)
	if guarding and not fx.get("guard_break", false):
		extra *= float(c.get("guard", {}).get("damage_mult", 0.5))
	if rel == "counter" and not guarding and _effects_of(mv[o]).get("deflect", false):
		extra *= 1.0 - float(c.get("deflect_ratio", 0.5))
	var attr := float(att["attrs"].get(arts.class_attr(my_cls), 0))
	var raw := MartialArts.damage_formula(float(m.get("power", 0)), attr, coef, proficiency_for(s, m["art_id"]), extra)

	if s == "a":
		var key := rel if rel != "neutral" else "vs_guard"
		var t := str(m.get("text", {}).get(key, ""))
		if t == "":
			t = arts.generic_text(key)
		rl.append(_fmt(t, att, de))
	if float(de.get("dodge", 0.0)) > 0.0 and rng.randf() < float(de["dodge"]):
		rl.append(_fmt(arts.generic_text("dodge"), att, de))
		return 0
	var dmg := maxi(1, roundi(raw))
	de["hp"] = int(de["hp"]) - dmg
	var total := dmg

	if fx.has("lifesteal"):
		att["hp"] = mini(int(att["max_hp"]), int(att["hp"]) + roundi(dmg * float(fx["lifesteal"])))
	if fx.has("drain_inner"):
		de["inner"] = maxf(0.0, float(de["inner"]) - float(fx["drain_inner"]))
	if fx.has("poison"):
		status[o]["poison"] = {"damage": int(fx["poison"].get("damage", 0)), "turns": int(fx["poison"].get("turns", 0))}
	if fx.has("internal_injury"):
		status[o]["internal"] = {"inner": float(fx["internal_injury"].get("inner", 0)), "turns": int(fx["internal_injury"].get("turns", 0))}
	if fx.has("initiative_down"):
		status[o]["init_down"] = float(fx["initiative_down"])
	if fx.get("subdue", false) and not guarding:
		status[o]["subdued"] = 2
		rl.append(_fmt(arts.generic_text("subdued"), att, de))
	if fx.get("combo", false) and rel == "counter" and int(de["hp"]) > 0:
		var extra_hit := maxi(1, roundi(raw * float(c.get("combo_ratio", 0.5))))
		de["hp"] = int(de["hp"]) - extra_hit
		total += extra_hit
		rl.append(_fmt(arts.generic_text("combo"), att, de))
	return total

func _can_spare(s: String) -> bool:
	if over or not options.get("allow_spare", true):
		return false
	var o := _other(s)
	if int(status[o].get("subdued", 0)) > 0:
		return true
	var cfg: Dictionary = arts.combat_param("spare", {})
	var mine := float(fighters[s]["hp"]) / maxf(1.0, float(fighters[s]["max_hp"]))
	var theirs := float(fighters[o]["hp"]) / maxf(1.0, float(fighters[o]["max_hp"]))
	return theirs <= float(cfg.get("max_opponent_hp_ratio", 0.5)) and mine > theirs

func _can_assist(s: String) -> bool:
	var cid := str(fighters[s].get("companion", ""))
	if cid == "" or assist_used[s] or over:
		return false
	return str(arts.get_companion(cid).get("assist", "none")) != "none"

func _do_assist(s: String, cls: Dictionary, actions: Dictionary, rl: Array[String]) -> int:
	var o := _other(s)
	var comp: Dictionary = arts.get_companion(str(fighters[s]["companion"]))
	assist_used[s] = true
	var helper := {"name": comp.get("name", "")}
	if comp.get("assist", "") == "heal":
		var f: Dictionary = fighters[s]
		f["hp"] = mini(int(f["max_hp"]), int(f["hp"]) + int(comp.get("heal", 0)))
		rl.append(_fmt(arts.generic_text("assist_heal"), helper, f))
		return 0
	var coef: float = arts.counter_coef(str(comp.get("class", "")), cls[o])
	var extra := 1.0
	if actions[o].get("guard", false):
		extra *= float(arts.combat_param("guard", {}).get("damage_mult", 0.5))
	var dmg := maxi(1, roundi(MartialArts.damage_formula(float(comp.get("power", 0)), float(comp.get("attr", 0)), coef, 1.0, extra)))
	fighters[o]["hp"] = int(fighters[o]["hp"]) - dmg
	rl.append(_fmt(arts.generic_text("assist_strike"), helper, fighters[o]))
	if comp.get("subdue", false):
		status[o]["subdued"] = 2
		rl.append(_fmt(arts.generic_text("subdued"), helper, fighters[o]))
	return dmg

func _end_of_round(rl: Array[String]) -> void:
	for s in ["a", "b"]:
		var f: Dictionary = fighters[s]
		var st: Dictionary = status[s]
		if int(st["poison"].get("turns", 0)) > 0:
			f["hp"] = int(f["hp"]) - int(st["poison"]["damage"])
			st["poison"]["turns"] = int(st["poison"]["turns"]) - 1
			rl.append(_fmt(arts.generic_text("poison_tick"), f, fighters[_other(s)]))
		if int(st["internal"].get("turns", 0)) > 0:
			f["inner"] = maxf(0.0, float(f["inner"]) - float(st["internal"]["inner"]))
			st["internal"]["turns"] = int(st["internal"]["turns"]) - 1
			rl.append(_fmt(arts.generic_text("internal_tick"), f, fighters[_other(s)]))
		f["inner"] = minf(float(f["max_inner"]), float(f["inner"]) + float(f["inner_regen"]))
		st["subdued"] = maxi(0, int(st["subdued"]) - 1)
	var a_down := int(fighters["a"]["hp"]) <= 0
	var b_down := int(fighters["b"]["hp"]) <= 0
	if a_down and b_down:
		_finish("draw", "ko")
		return
	if a_down:
		_finish("b", "ko")
		return
	if b_down:
		_finish("a", "ko")
		return
	# 頭目氣血過半後改變出招偏好
	var b: Dictionary = fighters["b"]
	if b.get("boss", false) and not boss_shifted and not b.get("shift", {}).is_empty():
		var ratio := float(arts.combat_param("boss_shift_hp_ratio", 0.5))
		if float(b["hp"]) <= float(b["max_hp"]) * ratio:
			boss_shifted = true
			b["prefer"] = str(b["shift"].get("prefer", b["prefer"]))
			rl.append(_fmt(arts.generic_text("boss_shift"), b, fighters["a"]))
	var max_rounds := int(options.get("max_rounds", arts.combat_param("max_rounds", 30)))
	if round_no >= max_rounds:
		var ra := float(fighters["a"]["hp"]) / maxf(1.0, float(fighters["a"]["max_hp"]))
		var rb := float(b["hp"]) / maxf(1.0, float(b["max_hp"]))
		_finish("a" if ra > rb else ("b" if rb > ra else "draw"), "timeout")

func _finish(w: String, how: String) -> void:
	over = true
	winner = w
	outcome = how

func _close_round(rl: Array[String], summary: Dictionary) -> Dictionary:
	var a: Dictionary = fighters["a"]
	var b: Dictionary = fighters["b"]
	rl.append(_fmt_status())
	lines.append_array(rl)
	summary["lines"] = rl
	summary["over"] = over
	summary["winner"] = winner
	summary["hp"] = {"a": int(a["hp"]), "b": int(b["hp"])}
	history.append(summary)
	_pending = {}
	return summary

func _fmt_status() -> String:
	var a: Dictionary = fighters["a"]
	var b: Dictionary = fighters["b"]
	return arts.generic_text("damage_line").format({
		"a_name": a.get("name", ""), "a_hp": maxi(0, int(a["hp"])), "a_max": a["max_hp"],
		"b_name": b.get("name", ""), "b_hp": maxi(0, int(b["hp"])), "b_max": b["max_hp"]})

static func _fmt(text: String, actor: Dictionary, target: Dictionary) -> String:
	return text.replace("{actor}", str(actor.get("name", ""))).replace("{target}", str(target.get("name", "")))
