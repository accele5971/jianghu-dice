## 每週日程：排 4 個時段，即時試算預期成長與疲勞。done 回傳 plan（Array）或 null（返回）。
extends "res://scripts/ui/screens/screen_base.gd"

const Art = preload("res://scripts/ui/art.gd")

const SLOT_NAMES := ["一", "二", "三", "四"]
const ERROR_TEXT := {"missing_facility": "缺少設施", "no_guest": "沒有合適住客", "weekly_limit": "每週限一次",
	"no_silver": "銀兩不足", "invalid_attr": "未選資質", "no_art": "未選武學", "unknown_activity": "未知功課"}

var plan: Array = []
var picking := -1          # 正在選第幾個時段
var picking_activity := ""  # 已選功課、正在選參數


func build() -> void:
	if plan.is_empty():
		plan = args.get("plan", []).duplicate(true)
		while plan.size() < 4:
			plan.append({"activity": "rest"})
	if picking >= 0:
		_build_picker()
	else:
		_build_plan()


func _slot_text(p: Dictionary) -> String:
	var t: String = session.activity_name(p.get("activity", ""))
	if p.has("attr"):
		t += "・" + UI.ATTR_NAMES.get(p["attr"], p["attr"])
	if p.has("art"):
		t += "・" + str(session.arts.get_art(p["art"]).get("name", p["art"]))
	return t


func _build_plan() -> void:
	header("%d月第%d週 日程" % [session.month(), session.week()])
	var pv: Dictionary = session.preview_plan(plan)
	var errors := {}
	for e in session.validate_plan(plan):
		errors[int(e["slot"])] = ERROR_TEXT.get(e["error"], e["error"])
	for i in plan.size():
		var row: Dictionary = pv["slots"][i]
		var detail := UI.gains_text(row["gains"])
		if float(row["art_xp"]) > 0.0:
			detail += ("　" if detail != "" else "") + "熟練%s" % UI.fmt_num(snappedf(float(row["art_xp"]), 1.0))
		if int(row["silver"]) != 0:
			detail += ("　" if detail != "" else "") + "銀%s" % UI.fmt_num(row["silver"])
		var fat := "疲%s 心%s" % [UI.fmt_num(row["fatigue"]), UI.fmt_num(row["mood"])]
		var text := "%s　%s\n%s" % [SLOT_NAMES[i], _slot_text(plan[i]), fat + ("　" + detail if detail != "" else "")]
		if errors.has(i):
			text = "%s　%s\n× %s（改休息）" % [SLOT_NAMES[i], _slot_text(plan[i]), errors[i]]
		var b := UI.button(text, _start_pick.bind(i), "ButtonCard")
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size = Vector2(0, 32)
		b.icon = Art.icon("act_" + str(plan[i].get("activity", "")))
		body.add_child(b)

	var sp := UI.panel("PanelSand")
	body.add_child(sp)
	var sv := UI.vbox(1)
	sp.add_child(sv)
	var b4: Dictionary = pv["before"]
	var af: Dictionary = pv["after"]
	var bands: Array = session.growth.data["fatigue_bands"]
	sv.add_child(UI.label("週末預估", "LabelMuted"))
	sv.add_child(UI.icon_label("fatigue", "疲勞 %d → %d（%s）" % [int(b4["state.fatigue"]), int(af["state.fatigue"]), UI.band_name(bands, float(af["state.fatigue"]))]))
	sv.add_child(UI.icon_label("mood", "心境 %d → %d" % [int(b4["state.mood"]), int(af["state.mood"])]))
	sv.add_child(UI.icon_label("silver", "銀 %d → %d" % [int(b4["res.silver"]), int(af["res.silver"])]))
	if int(af["state.fatigue"]) >= 70:
		sv.add_child(UI.label("太累了，該排靜坐或休息。", "LabelAccent"))
	body.add_child(UI.spacer())
	var go := UI.button("開始這一週", func(): emit_done(plan.duplicate(true)), "ButtonMain")
	go.custom_minimum_size = Vector2(0, 20)
	body.add_child(go)


func _start_pick(i: int) -> void:
	picking = i
	picking_activity = ""
	rebuild()


func _build_picker() -> void:
	if picking_activity == "":
		header("第%s時段：選功課" % SLOT_NAMES[picking], false)
		var list := scroll_list()
		for id in session.available_activities():
			var a: Dictionary = session.growth.activities[id]
			var desc := "疲%s 心%s" % [UI.fmt_num(a.get("fatigue", 0)), UI.fmt_num(a.get("mood", 0))]
			var g: Dictionary = a.get("growth", {})
			if not g.is_empty():
				desc += "　" + UI.gains_text(g)
			elif a.has("choice"):
				desc += "　資質擇一" + UI.fmt_num(a["choice"]["amount"])
			elif a.has("art_xp"):
				desc += "　武學熟練"
			var b := UI.button("%s\n%s" % [a.get("name", id), desc], _pick_activity.bind(id), "ButtonCard")
			b.alignment = HORIZONTAL_ALIGNMENT_LEFT
			b.icon = Art.icon("act_" + id)
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			list.add_child(b)
		body.add_child(UI.button("取消", _cancel_pick))
	else:
		header(session.activity_name(picking_activity), false)
		var kind: String = session.activity_param_kind(picking_activity)
		body.add_child(UI.label("選擇資質：" if kind == "attr" else "選擇武學："))
		var list := scroll_list()
		for opt in session.activity_param_options(picking_activity):
			var text: String
			if kind == "attr":
				text = "%s　目前 %d" % [UI.ATTR_NAMES.get(opt, opt), int(session.state.get_value("attr." + opt))]
			else:
				var xp := float(session.state.get_value("art.%s.xp" % opt))
				text = "%s　%s（%d）" % [session.arts.get_art(opt).get("name", opt), session.arts.tier_name(xp), int(xp)]
			var b := UI.button(text, _pick_param.bind(kind, opt), "ButtonCard")
			if kind == "attr":
				b.icon = Art.icon("attr_" + opt)
			b.alignment = HORIZONTAL_ALIGNMENT_LEFT
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			list.add_child(b)
		body.add_child(UI.button("取消", _cancel_pick))


func _pick_activity(id: String) -> void:
	if session.activity_param_kind(id) == "":
		plan[picking] = {"activity": id}
		picking = -1
	else:
		picking_activity = id
	rebuild()


func _pick_param(kind: String, value: String) -> void:
	plan[picking] = {"activity": picking_activity, kind: value}
	picking = -1
	picking_activity = ""
	rebuild()


func _cancel_pick() -> void:
	picking = -1
	picking_activity = ""
	rebuild()
