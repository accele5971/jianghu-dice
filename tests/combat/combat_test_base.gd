## 武學過招測試共用工具（檔名不以 test_ 開頭，不會被當成測試檔執行）。
extends "res://tests/test_case.gd"

const MartialArts = preload("res://scripts/core/martial_arts.gd")
const Combat = preload("res://scripts/core/combat.gd")
const CombatAI = preload("res://scripts/core/combat_ai.gd")

var arts = MartialArts.load_default()

func make_rng(seed_value: int = 1) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	return rng

## 四項過招資質相同的玩家方。
func player(attr: float, moves: Array, xp: float = 60.0, extra_values: Dictionary = {}, loadout_extra: Dictionary = {}) -> Dictionary:
	var v := {"attr.constitution": attr, "attr.inner_power": attr, "attr.agility": attr, "attr.insight": attr, "state.hp": 100}
	for art_id in arts.art_ids():
		v["art.%s.xp" % art_id] = xp
	for k in extra_values:
		v[k] = extra_values[k]
	var loadout := {"moves": moves}
	for k in loadout_extra:
		loadout[k] = loadout_extra[k]
	return arts.make_player_fighter(v, loadout)

## 數值可控的對手：資質全設為 attr、氣血 hp、威力乘數 1、熟練度 1、內力上限 20 + attr/2。
func dummy(attr: float, hp: int, moves: Array = ["foe.bandit_chop", "foe.bandit_wrap", "foe.bandit_slash"]) -> Dictionary:
	var f: Dictionary = arts.make_enemy_fighter("horse_bandit")
	for k in f["attrs"]:
		f["attrs"][k] = attr
	f["hp"] = hp
	f["max_hp"] = hp
	f["power_mult"] = 1.0
	f["prof_override"] = 1.0
	f["moves"] = moves
	f["max_inner"] = 20.0 + attr * 0.5
	f["inner"] = f["max_inner"]
	return f

## 每回合固定出同一個動作的對手策略。
func fixed(action: Dictionary) -> Callable:
	return func(_view, _combat): return action
