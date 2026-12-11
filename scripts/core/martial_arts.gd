## 武學資料庫：讀取 data/martial_arts.json 與 data/enemies.json，
## 提供熟練度、相剋、學習條件查詢，並把「遊戲狀態快照」或對手資料組成過招用的 fighter 字典。
##
## 不依賴 GameState：make_player_fighter() 收一個「鍵 → 值」的普通字典（ARCHITECTURE.md 的共用狀態鍵，
## 例如 {"attr.agility": 35, "state.hp": 80, "art.hanzhou_sword.xp": 120}），由遊戲層自行從 GameState 取值。
##
## 用法：
##   const MartialArts = preload("res://scripts/core/martial_arts.gd")
##   var arts = MartialArts.load_default()
extends RefCounted

const ARTS_PATH := "res://data/martial_arts.json"
const ENEMIES_PATH := "res://data/enemies.json"
const CLASS_IDS := ["gang", "rou", "kuai"]
const COMBAT_ATTRS := ["attr.constitution", "attr.inner_power", "attr.agility", "attr.insight"]

var data: Dictionary = {}
var enemy_data: Dictionary = {}

static func load_default() -> RefCounted:
	var script: GDScript = load("res://scripts/core/martial_arts.gd")
	var inst = script.new()
	inst.load_from(ARTS_PATH, ENEMIES_PATH)
	return inst

func load_from(arts_path: String, enemies_path: String) -> void:
	data = _read_json(arts_path)
	enemy_data = _read_json(enemies_path)

static func _read_json(path: String) -> Dictionary:
	var text := FileAccess.get_file_as_string(path)
	var parsed = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("martial_arts: cannot parse " + path)
		return {}
	return parsed

# ---------------------------------------------------------------- 參數

func combat_param(key: String, default_value = null):
	return data.get("combat", {}).get(key, default_value)

func class_name_zh(cls: String) -> String:
	if cls == "any":
		return "三類皆通"
	return data.get("classes", {}).get(cls, {}).get("name", "")

func class_attr(cls: String) -> String:
	return data.get("classes", {}).get(cls, {}).get("attr", "")

# ---------------------------------------------------------------- 相剋

## a 是否克制 b（剛克柔、柔克快、快克剛）。
func beats(a: String, b: String) -> bool:
	if a == "" or b == "":
		return false
	return data.get("classes", {}).get(a, {}).get("beats", "") == b

## 克制 b 的類別。
func counter_of(b: String) -> String:
	for c in CLASS_IDS:
		if beats(c, b):
			return c
	return ""

## "counter" / "countered" / "same"；任一方無類別（守勢）時為 "neutral"。
func relation(a: String, b: String) -> String:
	if a == "" or b == "":
		return "neutral"
	if beats(a, b):
		return "counter"
	if beats(b, a):
		return "countered"
	return "same"

## 相剋係數。同類時內力（當下內力池）較高者再 ×1.2。
func counter_coef(my_class: String, their_class: String, my_inner: float = 0.0, their_inner: float = 0.0) -> float:
	var c: Dictionary = data.get("combat", {})
	match relation(my_class, their_class):
		"counter":
			return float(c.get("counter_coef", 1.5))
		"countered":
			return float(c.get("countered_coef", 0.6))
		"same":
			var coef := float(c.get("same_coef", 1.0))
			if my_inner > their_inner:
				coef *= float(c.get("same_class_higher_inner_mult", 1.2))
			return coef
	return float(c.get("vs_guard_coef", 1.0))

## 企劃公式：威力 × (1 + 對應資質/100) × 相剋係數 × 熟練度係數（× 其他乘數）。
static func damage_formula(power: float, attr: float, counter: float, proficiency: float, extra_mult: float = 1.0) -> float:
	return power * (1.0 + attr / 100.0) * counter * proficiency * extra_mult

# ---------------------------------------------------------------- 熟練度

func tiers() -> Array:
	return data.get("proficiency_tiers", [])

## 0 初窺、1 小成、2 大成、3 圓滿。
func tier_index(xp: float) -> int:
	var idx := 0
	var t := tiers()
	for i in t.size():
		if xp >= float(t[i].get("xp", 0)):
			idx = i
	return idx

func tier_name(xp: float) -> String:
	var t := tiers()
	if t.is_empty():
		return ""
	return t[tier_index(xp)].get("name", "")

func proficiency_coef(xp: float) -> float:
	var t := tiers()
	if t.is_empty():
		return 1.0
	return float(t[tier_index(xp)].get("coef", 1.0))

## 目前熟練度可用的招式欄位（1–4）。
func unlocked_slots(art_id: String, xp: float) -> Array:
	var art := get_art(art_id)
	if art.get("special", {}).get("all_moves_unlocked", false):
		return [1, 2, 3, 4] if tier_index(xp) >= 2 else [1, 2, 3]
	var out: Array = []
	var t := tiers()
	var idx := tier_index(xp)
	for i in range(0, idx + 1):
		for s in t[i].get("unlock_slots", []):
			out.append(int(s))
	return out

func available_moves(art_id: String, xp: float) -> Array:
	var slots := unlocked_slots(art_id, xp)
	var out: Array = []
	for m in get_art(art_id).get("moves", []):
		if int(m.get("slot", 0)) in slots:
			out.append(art_id + "." + str(m.get("id")))
	return out

# ---------------------------------------------------------------- 查詢

func art_ids() -> Array:
	return data.get("arts", {}).keys()

func get_art(art_id: String) -> Dictionary:
	return data.get("arts", {}).get(art_id, {})

## move_id 格式："<art_id>.<move_id>"，對手專用招式為 "foe.<id>"。
## 回傳的字典含 art_id、full_id，以及招式本身的欄位。
func get_move(move_id: String) -> Dictionary:
	var parts := move_id.split(".", true, 1)
	if parts.size() != 2:
		return {}
	var m: Dictionary = {}
	if parts[0] == "foe":
		m = enemy_data.get("moves", {}).get(parts[1], {}).duplicate(true)
	else:
		for mv in get_art(parts[0]).get("moves", []):
			if str(mv.get("id")) == parts[1]:
				m = mv.duplicate(true)
				break
	if m.is_empty():
		return {}
	m["art_id"] = parts[0]
	m["full_id"] = move_id
	return m

func get_companion(id: String) -> Dictionary:
	return data.get("companions", {}).get(id, {})

func generic_text(key: String) -> String:
	return data.get("generic_text", {}).get(key, "")

## 以普通字典評估 ARCHITECTURE.md 格式的條件（AND）。
static func check_conditions(values: Dictionary, conditions: Array) -> bool:
	for c in conditions:
		var v = values.get(c.get("key", ""), 0)
		if typeof(v) == TYPE_BOOL:
			v = 1 if v else 0
		if c.has("gte") and not (float(v) >= float(c["gte"])):
			return false
		if c.has("lte") and not (float(v) <= float(c["lte"])):
			return false
		if c.has("eq"):
			var e = c["eq"]
			if typeof(e) == TYPE_BOOL:
				e = 1 if e else 0
			if float(v) != float(e):
				return false
		if c.has("neq"):
			var n = c["neq"]
			if typeof(n) == TYPE_BOOL:
				n = 1 if n else 0
			if float(v) == float(n):
				return false
	return true

func can_learn(art_id: String, values: Dictionary) -> bool:
	var art := get_art(art_id)
	if art.is_empty():
		return false
	return check_conditions(values, art.get("requirements", []))

# ---------------------------------------------------------------- fighter

## 由遊戲狀態快照組出玩家方 fighter。
## values：共用狀態鍵 → 值（attr.*、state.hp、art.<id>.xp …；缺的鍵視為 0，state.hp 缺省 100）。
## loadout：{"moves": ["hanzhou_sword.hanjiang_dianxue", ...]（最多 4 招）, "inner_art": "zhishui_heart",
##           "light_art": "tasha_xing", "misc_arts": ["tianji_calc"], "companion": "lei_zhenyue",
##           "name": "燕歸", "power_mult": 1.0, "weapon_mult": {"sword": 1.1}}
## 未達熟練度的招式會被移到 fighter.locked_moves，不會出現在可用招式中。
func make_player_fighter(values: Dictionary, loadout: Dictionary) -> Dictionary:
	var attrs := {}
	for k in COMBAT_ATTRS:
		attrs[k] = float(values.get(k, 0))
	var art_xp := {}
	for art_id in art_ids():
		var key: String = "art.%s.xp" % art_id
		if values.has(key):
			art_xp[art_id] = float(values[key])
	var moves: Array = []
	var locked: Array = []
	var max_slots := int(combat_param("max_slots", 4))
	for mid in loadout.get("moves", []):
		var m := get_move(str(mid))
		if m.is_empty():
			push_warning("martial_arts: unknown move " + str(mid))
			continue
		if moves.size() >= max_slots:
			break
		var xp := float(art_xp.get(m["art_id"], 0))
		if str(mid) in available_moves(m["art_id"], xp):
			moves.append(str(mid))
		else:
			locked.append(str(mid))
	var f := _base_fighter("player", str(loadout.get("name", "燕歸")), attrs)
	f["hp"] = int(values.get("state.hp", 100))
	f["max_hp"] = 100
	f["moves"] = moves
	f["locked_moves"] = locked
	f["art_xp"] = art_xp
	f["is_player"] = true
	f["power_mult"] = float(loadout.get("power_mult", 1.0))
	f["weapon_mult"] = loadout.get("weapon_mult", {})
	f["companion"] = str(loadout.get("companion", ""))
	f["inner_art"] = str(loadout.get("inner_art", ""))
	f["light_art"] = str(loadout.get("light_art", ""))
	_apply_passives(f, [f["inner_art"], f["light_art"]] + Array(loadout.get("misc_arts", [])))
	f["inner"] = f["max_inner"]
	return f

## 由 enemies.json 組出對手 fighter。risk > 0 時以該險惡度重新換算資質與氣血（同一對手出現在不同地點、
## 或冬季險惡度 +1 時用；超出 1–5 時取邊界）。
func make_enemy_fighter(enemy_id: String, risk: int = 0) -> Dictionary:
	var e: Dictionary = enemy_data.get("enemies", {}).get(enemy_id, {})
	if e.is_empty():
		push_error("martial_arts: unknown enemy " + enemy_id)
		return {}
	var r := risk if risk > 0 else int(e.get("risk", 1))
	r = clampi(r, 1, enemy_data.get("risk_table", {}).size())  # 冬季險惡 +1 可能超出表格，取最高一級
	var row: Dictionary = enemy_data.get("risk_table", {}).get(str(r), {})
	var base_attr := float(row.get("attr", 20))
	var attrs := {}
	var profile: Dictionary = e.get("attr_profile", {})
	for k in COMBAT_ATTRS:
		attrs[k] = roundf(base_attr * float(profile.get(k, 1.0)))
	var f := _base_fighter(enemy_id, str(e.get("name", enemy_id)), attrs)
	var hp := int(round(float(row.get("hp", 60)) * float(e.get("hp_mult", 1.0))))
	f["hp"] = hp
	f["max_hp"] = hp
	f["moves"] = Array(e.get("moves", [])).duplicate()
	f["prof_override"] = float(e.get("proficiency_coef", row.get("proficiency_coef", 1.0)))
	f["power_mult"] = float(row.get("power_mult", 1.0)) * float(e.get("power_mult", 1.0))
	f["faction"] = str(e.get("faction", ""))
	f["prefer"] = str(e.get("prefer", ""))
	f["base_prefer"] = f["prefer"]
	f["boss"] = bool(e.get("boss", false))
	f["shift"] = e.get("shift", {})
	f["risk"] = r
	f["dodge"] = float(e.get("dodge", 0.0))
	f["initiative_bonus"] = float(e.get("initiative_bonus", 0.0))
	f["inner"] = f["max_inner"]
	return f

func enemy_ids() -> Array:
	return enemy_data.get("enemies", {}).keys()

func get_enemy(enemy_id: String) -> Dictionary:
	return enemy_data.get("enemies", {}).get(enemy_id, {})

func recommended_attr(risk: int) -> float:
	return float(enemy_data.get("risk_table", {}).get(str(risk), {}).get("attr", 20))

func _base_fighter(id: String, fname: String, attrs: Dictionary) -> Dictionary:
	var inner_cfg: Dictionary = combat_param("inner", {})
	var guard_cfg: Dictionary = combat_param("guard", {})
	var max_inner := float(inner_cfg.get("base_max", 20)) + float(attrs.get("attr.inner_power", 0)) * float(inner_cfg.get("per_inner_power", 0.5))
	return {
		"id": id, "name": fname, "attrs": attrs,
		"hp": 100, "max_hp": 100,
		"max_inner": roundf(max_inner), "inner": roundf(max_inner),
		"inner_regen": float(inner_cfg.get("regen_per_round", 2)),
		"guard_restore": float(guard_cfg.get("restore", 15)),
		"initiative_bonus": 0.0, "dodge": 0.0, "always_clear": false,
		"moves": [], "art_xp": {}, "prof_override": -1.0,
		"power_mult": 1.0, "weapon_mult": {},
		"faction": "", "prefer": "", "base_prefer": "", "boss": false, "shift": {},
		"companion": "", "is_player": false,
	}

func _apply_passives(f: Dictionary, art_list: Array) -> void:
	for art_id in art_list:
		if str(art_id) == "":
			continue
		var sp: Dictionary = get_art(str(art_id)).get("special", {})
		f["max_inner"] = float(f["max_inner"]) + float(sp.get("max_inner", 0))
		f["inner_regen"] = float(f["inner_regen"]) + float(sp.get("regen", 0))
		f["guard_restore"] = float(f["guard_restore"]) + float(sp.get("guard_restore", 0))
		f["initiative_bonus"] = float(f["initiative_bonus"]) + float(sp.get("initiative", 0))
		f["dodge"] = float(f["dodge"]) + float(sp.get("dodge", 0))
		if sp.get("always_clear", false):
			f["always_clear"] = true
