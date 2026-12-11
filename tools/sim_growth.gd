## 三年成長與客棧規模模擬（養成系統「三年成長目標」、客棧經營「數值驗證」）。
## 用法：godot --headless --path . -s res://tools/sim_growth.gd [-- seeds=10] [dim=1,0.6,0.3] [dim_at=40,70] [scale=1.0]
##   dim / dim_at / scale 只在記憶體中覆寫遞減係數、遞減門檻、功課資質基礎值倍率，
##   用來試算調整方案；不會改動 data/*.json。
##
## 只用 data/*.json 的企劃數值與 scripts/core/ 的規則；三條路線的排程是腳本化的「合理玩法」。
## 闖蕩與事件尚未實作：下方 ALLOWANCE 是明確標示的暫代額度（可調），
## 輸出會同時列出「只有功課」與「功課 + 暫代額度」兩種結果。
extends SceneTree

const GameState = preload("res://scripts/core/game_state.gd")
const Schedule = preload("res://scripts/core/schedule.gd")
const Growth = preload("res://scripts/core/growth.gd")
const Inn = preload("res://scripts/core/inn.gd")
const EventScheduler = preload("res://scripts/core/event_scheduler.gd")

# =====================================================================
# 暫代額度：闖蕩與事件（未實作）。全部可調；數字是估計，不是企劃值。
# 估法：一輪約 120 則事件（主線 36、節慶 21、日常 ~25、江湖 ~20、情誼 ~15、危機/奇遇 ~5），
# 假設平均每則給約 1 點資質（多數效果是好感、性格與旗標），偏向該路線的選項 → 每月約 3 點。
# =====================================================================
const ALLOWANCE := {
	# 每月月底直接加的資質點（等同事件效果 add，不經成長公式）
	"attr_per_month": {
		"specialist": {"MAIN": 1.0, "courage": 0.6, "insight": 0.3, "constitution": 0.3, "inner_power": 0.3, "charm": 0.2},
		"balanced": {"constitution": 0.45, "inner_power": 0.45, "agility": 0.45, "insight": 0.45, "courage": 0.75, "charm": 0.45},
		"free": {"courage": 1.2, "charm": 0.8, "agility": 0.3, "insight": 0.3, "constitution": 0.2, "inner_power": 0.2},
	},
	# 闖蕩淨收入（扣路費）每月，依年份
	"expedition_silver_by_year": [20, 40, 60],
	# 闖蕩與主線過招勝場：每勝 +1 名聲，假設每月 1 勝
	"fame_wins_per_month": 1,
	# 第 5 章盟主賜匾（掛匾）：名聲 +10、打雜 +5 兩（主線事件，此處腳本化）
	"plaque_month": 5,
	"plaque_fame": 10,
	# 闖蕩實戰熟練（每次使用 +3）：假設每月 4 次
	"art_xp_per_month": 12,
}

# 購買秘笈（書肆每季一本，200–400 兩）：路線 → [[月, 銀兩], ...]
const MANUAL_PURCHASES := {
	"specialist": [[6, 300], [15, 400]],
	"balanced": [[9, 300]],
	"free": [],
}

# 客棧經營策略（所有路線相同）：能升級就升級；升級只差銀兩時存錢；
# 否則依序蓋設施；3 級起雇滿夥計。
const FACILITY_PRIORITY := ["kitchen", "storyteller_stage", "cellar", "pharmacy", "stable"]
const HIRE_FROM_LEVEL := 3

const TARGETS := {
	"specialist": [55, 75, 88],
	"balanced": [35, 50, 62],
	"free": [40, 60, 75],
}

const ROUTES := [
	{"id": "specialist", "label": "專精一項（身法，開局「愛爬屋頂」）", "profile": "nimble", "main": "agility", "art": "liuyun_sword", "policy": "strict", "chores": "occasional"},
	{"id": "specialist", "label": "專精一項（身法，預設開局）", "profile": "default", "main": "agility", "art": "liuyun_sword", "policy": "strict", "chores": "occasional"},
	{"id": "balanced", "label": "均衡發展（預設開局）", "profile": "default", "policy": "kind", "chores": "weekly"},
	{"id": "free", "label": "放任結交（開局「愛幫忙招呼客人」）", "profile": "warm", "policy": "lenient", "chores": "weekly"},
]

var growth
var inn
var growth_data: Dictionary


func _initialize() -> void:
	var seeds := 10
	growth_data = GameState.load_json(GameState.GROWTH_PATH)
	var act_data: Dictionary = GameState.load_json(Growth.ACTIVITIES_PATH)
	var overrides := []
	for a in OS.get_cmdline_user_args():
		if a.begins_with("seeds="):
			seeds = int(a.substr(6))
		elif a.begins_with("dim="):
			var cs := a.substr(4).split(",")
			for i in cs.size():
				growth_data["diminishing_bands"][i]["coef"] = float(cs[i])
			overrides.append(a)
		elif a.begins_with("dim_at="):
			var ts := a.substr(7).split(",")
			for i in ts.size():
				growth_data["diminishing_bands"][i]["below"] = float(ts[i])
			overrides.append(a)
		elif a.begins_with("scale="):
			var k := float(a.substr(6))
			for id in act_data["activities"]:
				var act: Dictionary = act_data["activities"][id]
				for at in act.get("growth", {}):
					act["growth"][at] = float(act["growth"][at]) * k
				if act.has("choice"):
					act["choice"]["amount"] = float(act["choice"]["amount"]) * k
			overrides.append(a)
	growth = Growth.new(growth_data, act_data)
	inn = Inn.new()
	print("=== 三年成長模擬（%d 個種子平均；資質為年末值） ===" % seeds)
	if overrides.size() > 0:
		print("*** 試算覆寫（非企劃值）：%s ***" % " ".join(overrides))
	print("暫代額度（闖蕩／事件，未實作）：每月資質約 3 點、闖蕩銀兩 %s/月、名聲 +%d/月、第 %d 月掛匾。" % [
		str(ALLOWANCE["expedition_silver_by_year"]), ALLOWANCE["fame_wins_per_month"], ALLOWANCE["plaque_month"]])
	print("")
	var inn_rows := []
	for route in ROUTES:
		var base := _avg_runs(route, false, seeds)
		var full := _avg_runs(route, true, seeds)
		_print_growth(route, base, full)
		inn_rows.append([route, base, full])
	print("")
	print("=== 客棧規模時間線（升級生效的月份＝上月月結後；括號為年-季；10 局中位數） ===")
	print("目標：每週打雜 1 次 → Lv4 第二年中（約第 18–20 月）、Lv5 第三年初（約第 25–27 月）；只在缺錢時打雜 → 約停在 Lv3。")
	for row in inn_rows:
		_print_inn(row[0], row[1], "只有功課")
		_print_inn(row[0], row[2], "含暫代額度")
	quit()


# --- 排程腳本 -----------------------------------------------------------

func _guidance_attr(st, prefer: Array) -> String:
	var allowed: Array = growth.choice_attrs(st, "master_guidance")
	for a in prefer:
		if a in allowed:
			return a
	return allowed[0]


func _lowest_attrs(st) -> Array:
	var attrs: Array = st.data["attrs"].duplicate()
	attrs.sort_custom(func(x, y): return st.attr(x) < st.attr(y))
	return attrs


func _activity_for(st, attr: String) -> Dictionary:
	match attr:
		"constitution", "agility":
			return {"activity": "train_attr", "attr": attr}
		"inner_power":
			return {"activity": "meditate"}
		"insight":
			return {"activity": "study"}
		_:
			if int(st.get_value("res.silver")) >= 10:
				return {"activity": "socialize"}
			return {"activity": "chores"}


func _plan(route: Dictionary, st, week_no: int) -> Array:
	var fatigue: int = st.get_value("state.fatigue")
	var silver: int = st.get_value("res.silver")
	match route["id"]:
		"specialist":
			var main: String = route["main"]
			if fatigue >= 45:
				var last := {"activity": "chores"} if silver < 150 else {"activity": "socialize"}
				return [{"activity": "rest"}, {"activity": "meditate"}, {"activity": "study"}, last]
			return [
				{"activity": "train_attr", "attr": main},
				{"activity": "train_art", "art": route["art"]},
				{"activity": "master_guidance", "attr": _guidance_attr(st, [main])},
				{"activity": "meditate"},
			]
		"balanced":
			if fatigue >= 45:
				return [{"activity": "rest"}, {"activity": "meditate"}, {"activity": "study"}, {"activity": "chores"}]
			var low := _lowest_attrs(st)
			var g := _guidance_attr(st, low)
			var rest_low := low.filter(func(a): return a != g)
			var p := [{"activity": "master_guidance", "attr": g}]
			p.append(_activity_for(st, rest_low[0]))
			var second := _activity_for(st, rest_low[1])
			if second["activity"] == p[1]["activity"] and second.get("attr", "") == p[1].get("attr", ""):
				second = _activity_for(st, rest_low[2])
			p.append(second)
			p.append({"activity": "chores"})
			return p
		"free":
			var p2 := [{"activity": "socialize"}, {"activity": "chores"}]
			if week_no % 2 == 0:
				p2.append({"activity": "master_guidance", "attr": _guidance_attr(st, ["courage", "charm", "agility"])})
			else:
				p2.append({"activity": "socialize"})
			p2.append({"activity": "rest"})
			if silver < 20:
				p2[0] = {"activity": "chores"}
			return p2
	return []


# --- 單次模擬 -----------------------------------------------------------

## 回傳這次升到的等級（可能連升）。
func _manage_inn(st) -> Array:
	var ups := []
	while inn.upgrade(st):
		ups.append(st.get_value("inn.level"))
	if inn.can_upgrade(st) != "silver":
		for f in FACILITY_PRIORITY:
			if inn.can_build(st, f) == "":
				inn.build(st, f)
				break
	if int(st.get_value("inn.level")) >= HIRE_FROM_LEVEL:
		while inn.hire_staff(st):
			pass
	return ups


func _run(route: Dictionary, allowance: bool, seed: int) -> Dictionary:
	var st = GameState.new(route["profile"], growth_data)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var s = Schedule.new(st, rng, growth, inn, EventScheduler.new(null, []))
	growth.set_teaching_policy(st, route["policy"])
	var year_end := []
	var level_month := {1: 1}
	var reach := {}
	var week_no := 0
	var slots := 0
	var focus_slots := 0
	var purchases: Array = MANUAL_PURCHASES[route["id"]]
	while not st.game_over:
		var month: int = st.get_value("time.month")
		var week: int = st.get_value("time.week")
		var rep: Dictionary = s.run_week(_plan(route, st, week_no))
		week_no += 1
		for r in rep["slots"]:
			slots += 1
			if route["id"] == "specialist":
				var a: String = r["activity"]
				var at: String = r["result"]["params"].get("attr", "")
				if a == "train_art" or ((a == "train_attr" or a == "master_guidance") and at == route["main"]):
					focus_slots += 1
		if week == 4:
			# 月底（月結已在 run_week 內完成）：闖蕩暫代額度 → 客棧經營
			if allowance:
				_apply_allowance(route, st, month)
			for pch in purchases:
				if int(pch[0]) == month:
					st.add_value("res.silver", -int(pch[1]))
			# 月結後時間已推進到下個月：升級記在「新的一個月月初」
			for lvl in _manage_inn(st):
				level_month[lvl] = st.get_value("time.month")
			var obs := _observed(route, st)
			for th in [40, 50]:
				if obs >= th and not reach.has(th):
					reach[th] = month
			if month % 12 == 0:
				year_end.append({"obs": obs, "attrs": _attrs(st), "xp": st.get_value("art.%s.xp" % route.get("art", "none")), "silver": st.get_value("res.silver"), "fame": st.get_value("inn.fame"), "bond": st.get_value("bond.master")})
	return {"year_end": year_end, "level_month": level_month, "reach": reach,
		"focus_share": float(focus_slots) / maxf(slots, 1), "final_level": st.get_value("inn.level"),
		"dominant": st.dominant_traits}


func _apply_allowance(route: Dictionary, st, month: int) -> void:
	var table: Dictionary = ALLOWANCE["attr_per_month"][route["id"]]
	for k in table:
		var attr: String = route["main"] if k == "MAIN" else k
		st.add_value("attr." + attr, table[k])
	var y: int = (month - 1) / 12 + 1
	st.add_value("res.silver", ALLOWANCE["expedition_silver_by_year"][y - 1])
	st.add_value("inn.fame", ALLOWANCE["fame_wins_per_month"])
	if month == ALLOWANCE["plaque_month"]:
		st.add_value("inn.fame", ALLOWANCE["plaque_fame"])
		st.set_value("flag.hung_plaque", true)
	if route.has("art"):
		st.add_value("art.%s.xp" % route["art"], ALLOWANCE["art_xp_per_month"])


func _attrs(st) -> Dictionary:
	var d := {}
	for a in st.data["attrs"]:
		d[a] = st.attr(a)
	return d


func _observed(route: Dictionary, st) -> float:
	match route["id"]:
		"specialist":
			return st.attr(route["main"])
		"balanced":
			var s := 0.0
			for a in st.data["attrs"]:
				s += st.attr(a)
			return s / st.data["attrs"].size()
		_:
			return (st.attr("charm") + st.attr("courage")) / 2.0


func _avg_runs(route: Dictionary, allowance: bool, seeds: int) -> Dictionary:
	var runs := []
	for sd in range(1, seeds + 1):
		runs.append(_run(route, allowance, sd))
	var out := {"obs": [0.0, 0.0, 0.0], "charm": [0.0, 0.0, 0.0], "courage": [0.0, 0.0, 0.0], "xp": [0.0, 0.0, 0.0],
		"silver": [0.0, 0.0, 0.0], "fame": [0.0, 0.0, 0.0], "bond": [0.0, 0.0, 0.0],
		"level_month": {}, "level_month_range": {}, "reach": {}, "focus": 0.0, "final_level": 0.0, "dominant": runs[0]["dominant"]}
	for r in runs:
		for y in 3:
			var ye: Dictionary = r["year_end"][y]
			out["obs"][y] += ye["obs"] / seeds
			out["charm"][y] += ye["attrs"]["charm"] / seeds
			out["courage"][y] += ye["attrs"]["courage"] / seeds
			out["xp"][y] += float(ye["xp"]) / seeds
			out["silver"][y] += float(ye["silver"]) / seeds
			out["fame"][y] += float(ye["fame"]) / seeds
			out["bond"][y] += float(ye["bond"]) / seeds
		out["focus"] += r["focus_share"] / seeds
		out["final_level"] += float(r["final_level"]) / seeds
	for lvl in range(2, 6):
		var ms := []
		for r in runs:
			if r["level_month"].has(lvl):
				ms.append(r["level_month"][lvl])
		if ms.size() > 0:
			ms.sort()
			out["level_month"][lvl] = ms[ms.size() / 2]
			out["level_month_range"][lvl] = [ms[0], ms[ms.size() - 1], ms.size()]
	for th in [40, 50]:
		var ms2 := []
		for r in runs:
			if r["reach"].has(th):
				ms2.append(r["reach"][th])
		if ms2.size() > 0:
			ms2.sort()
			out["reach"][th] = ms2[ms2.size() / 2]
	return out


# --- 輸出 ---------------------------------------------------------------

func _pct(v: float, t: float) -> String:
	return "%+.0f%%" % ((v - t) / t * 100.0)


func _ym(month: int) -> String:
	var y := (month - 1) / 12 + 1
	var seasons := ["冬", "春", "夏", "秋"]
	return "%d（Y%d%s）" % [month, y, seasons[((month - 1) % 12) / 3]]


func _print_growth(route: Dictionary, base: Dictionary, full: Dictionary) -> void:
	var t: Array = TARGETS[route["id"]]
	var what: String = {"specialist": "主資質", "balanced": "六項平均", "free": "魅力、膽識平均"}[route["id"]]
	print("【%s】觀察：%s" % [route["label"], what])
	print("  %-14s %18s %18s %18s" % ["", "第一年末", "第二年末", "第三年末"])
	print("  %-14s %18s %18s %18s" % ["目標", str(t[0]), str(t[1]), str(t[2])])
	for pair in [["只有功課", base], ["含暫代額度", full]]:
		var d: Dictionary = pair[1]
		var cells := []
		for y in 3:
			cells.append("%.1f (%s)" % [d["obs"][y], _pct(d["obs"][y], t[y])])
		print("  %-12s %18s %18s %18s" % [pair[0], cells[0], cells[1], cells[2]])
	if route["id"] == "free":
		print("  （含額度）魅力 %.1f / %.1f / %.1f，膽識 %.1f / %.1f / %.1f" % [full["charm"][0], full["charm"][1], full["charm"][2], full["courage"][0], full["courage"][1], full["courage"][2]])
		print("  （只有功課）魅力 %.1f / %.1f / %.1f，膽識 %.1f / %.1f / %.1f" % [base["charm"][0], base["charm"][1], base["charm"][2], base["courage"][0], base["courage"][1], base["courage"][2]])
	if route["id"] == "specialist":
		print("  主修武學熟練（只有功課）：%.0f / %.0f / %.0f（大成 180、圓滿 400）；專精時段占比 %.0f%%" % [base["xp"][0], base["xp"][1], base["xp"][2], base["focus"] * 100.0])
	var r40 = base["reach"].get(40, -1)
	var r50 = base["reach"].get(50, -1)
	print("  40／50 門檻（只有功課）：第 %s 月／第 %s 月；師徒情誼年末 %.0f / %.0f / %.0f；主傾向 %s" % [
		str(r40), str(r50), base["bond"][0], base["bond"][1], base["bond"][2], str(base["dominant"])])
	print("")


func _print_inn(route: Dictionary, d: Dictionary, tag: String) -> void:
	var cells := []
	for lvl in range(2, 6):
		if d["level_month"].has(lvl):
			var rg: Array = d["level_month_range"][lvl]
			var extra := "" if rg[2] == 10 else " %d/10 局" % rg[2]
			cells.append("Lv%d %s%s" % [lvl, _ym(d["level_month"][lvl]), extra])
		else:
			cells.append("Lv%d —" % lvl)
	print("【%s｜打雜：%s｜%s】%s；年末銀兩 %.0f / %.0f / %.0f、名聲 %.0f / %.0f / %.0f" % [
		route["label"], {"occasional": "缺錢時", "weekly": "每週"}[route["chores"]], tag, "、".join(cells),
		d["silver"][0], d["silver"][1], d["silver"][2], d["fame"][0], d["fame"][1], d["fame"][2]])
