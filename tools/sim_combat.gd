## 過招平衡模擬。
## 用法：godot --headless --path . -s res://tools/sim_combat.gd [-- 場數]
## 1. 鏡像對戰：資質、招式、熟練度完全相同的兩人；玩家方用 reader / random / faction 策略，對手方用陣營偏好 AI。
##    企劃目標：讀對招約 70%、隨意出手約 50%。
## 2. 實際對手：徒弟資質 = 該險惡度建議資質，對每名對手打 N 場；
##    企劃目標：一般過招 3–5 回合，重要對決（boss）6–8 回合。
extends SceneTree

const MartialArts = preload("res://scripts/core/martial_arts.gd")
const Combat = preload("res://scripts/core/combat.gd")
const POLICIES := ["reader", "random", "faction"]
const PREFS := ["gang", "rou", "kuai", ""]

var arts

func _initialize() -> void:
	var n := 4000
	var args := OS.get_cmdline_user_args()
	if args.size() > 0 and args[0].is_valid_int():
		n = int(args[0])
	arts = MartialArts.load_default()
	print("== 鏡像對戰（資質相近，各 %d 場；對手 AI 偏好隨機） ==" % n)
	print("險惡  資質 | reader 勝率 回合 | random 勝率 回合 | faction 勝率 回合")
	var totals := {}
	for risk in range(1, 6):
		var row := "  %d    %2d  |" % [risk, int(arts.recommended_attr(risk))]
		for policy in POLICIES:
			var s := _mirror(risk, policy, n)
			row += "  %5.1f%%  %4.2f |" % [s["win"] * 100.0, s["rounds"]]
			if not totals.has(policy):
				totals[policy] = []
			totals[policy].append(s["win"])
		print(row)
	for policy in POLICIES:
		var sum := 0.0
		for w in totals[policy]:
			sum += w
		print("  平均 %-7s 勝率 %5.1f%%" % [policy, sum / totals[policy].size() * 100.0])

	print("")
	print("== 實際對手（徒弟資質 = 險惡度建議資質，各 %d 場） ==" % n)
	print("對手               險惡 boss 氣血 | reader 勝率 回合 | random 勝率 回合 | faction 勝率 回合")
	var normal_rounds := {"reader": [], "random": [], "faction": []}
	var boss_rounds := {"reader": [], "random": [], "faction": []}
	var ids: Array = arts.enemy_ids()
	ids.sort_custom(func(x, y): return int(arts.get_enemy(x)["risk"]) < int(arts.get_enemy(y)["risk"]) or (int(arts.get_enemy(x)["risk"]) == int(arts.get_enemy(y)["risk"]) and x < y))
	for eid in ids:
		var e: Dictionary = arts.get_enemy(eid)
		var risk := int(e["risk"])
		var ef: Dictionary = arts.make_enemy_fighter(eid)
		var row := "%-18s  %d   %s  %3d |" % [eid, risk, "Y" if e.get("boss", false) else " ", int(ef["max_hp"])]
		for policy in POLICIES:
			var s := _vs_enemy(eid, risk, policy, n)
			row += "  %5.1f%%  %4.2f |" % [s["win"] * 100.0, s["rounds"]]
			if e.get("boss", false):
				boss_rounds[policy].append(s["rounds"])
			elif eid != "drunkard" and eid != "masked_man":
				normal_rounds[policy].append(s["rounds"])
		print(row)
	for policy in POLICIES:
		print("  %-7s 一般對手平均回合 %4.2f（目標 3–5）；頭目平均回合 %4.2f（目標 6–8）" % [policy, _avg(normal_rounds[policy]), _avg(boss_rounds[policy])])
	quit()

## 依險惡度給出模擬用的徒弟資質與招式配置（假設，見 docs/dev/combat.md）。
func player_values(risk: int) -> Dictionary:
	var attr: float = arts.recommended_attr(risk)
	var v := {"attr.constitution": attr, "attr.inner_power": attr, "attr.agility": attr, "attr.insight": attr, "state.hp": 100}
	var xp: float = [0, 60, 120, 100, 200, 300][risk]
	for art_id in arts.art_ids():
		v["art.%s.xp" % art_id] = xp
	v["art.basic_fist.xp"] = maxf(xp, 60)
	return v

func player_loadout(risk: int) -> Dictionary:
	match risk:
		1:
			return {"moves": ["basic_fist.chong_quan", "basic_fist.tui_zhang", "basic_fist.sao_tui"]}
		2:
			return {"moves": ["basic_fist.chong_quan", "basic_fist.tui_zhang", "basic_fist.sao_tui", "bixie_needle.xiewei_zhen"]}
		3, 4:
			return {"moves": ["fengsha_blade.damo_guyan", "liuyun_sword.xingyun_chuxiu", "hanzhou_sword.hanjiang_dianxue", "basic_fist.chong_quan"], "inner_art": "zhishui_heart"}
		_:
			return {"moves": ["fengsha_blade.damo_guyan", "liuyun_sword.xingyun_chuxiu", "hanzhou_sword.hanjiang_dianxue", "chunshui_palm.mianli_cangzhen"], "inner_art": "zhishui_heart", "light_art": "tasha_xing"}

func _mirror(risk: int, policy: String, n: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	var wins := 0
	var rounds := 0
	for i in n:
		rng.seed = 100000 * risk + i
		var a: Dictionary = arts.make_player_fighter(player_values(risk), player_loadout(risk))
		var b: Dictionary = a.duplicate(true)
		b["name"] = "對手"
		b["is_player"] = false
		b["prefer"] = PREFS[i % PREFS.size()]
		b["base_prefer"] = b["prefer"]
		var c = Combat.new(arts, rng)
		var r: Dictionary = c.run_auto(a, b, policy, {"allow_spare": false})
		if r["winner"] == "a":
			wins += 1
		rounds += int(r["rounds"])
	return {"win": float(wins) / n, "rounds": float(rounds) / n}

func _vs_enemy(eid: String, risk: int, policy: String, n: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	var wins := 0
	var rounds := 0
	for i in n:
		rng.seed = 7000000 + i
		var a: Dictionary = arts.make_player_fighter(player_values(risk), player_loadout(risk))
		var b: Dictionary = arts.make_enemy_fighter(eid)
		var c = Combat.new(arts, rng)
		var r: Dictionary = c.run_auto(a, b, policy, {"allow_spare": false})
		if r["winner"] == "a":
			wins += 1
		rounds += int(r["rounds"])
	return {"win": float(wins) / n, "rounds": float(rounds) / n}

func _avg(xs: Array) -> float:
	if xs.is_empty():
		return 0.0
	var s := 0.0
	for x in xs:
		s += float(x)
	return s / xs.size()
