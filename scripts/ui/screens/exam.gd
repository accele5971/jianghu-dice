## 季末師門考校：顯示本季性格定型結果，選定下一季的教導方針與店規。
## args.quarter：schedule.end_week() 的 quarter 報告。done → {"teach": id, "inn": id}。
extends "res://scripts/ui/screens/screen_base.gd"

var teach := ""
var inn_policy := ""


func build() -> void:
	var st = session.state
	if teach == "":
		teach = st.teach_policy
		inn_policy = st.inn["policy"]
	var q: Dictionary = args.get("quarter", {})
	var quarter_no := int(args.get("quarter_no", 0))
	header("第%d季　師門考校" % quarter_no if quarter_no > 0 else "師門考校", false)
	var p := UI.panel("PanelSand")
	body.add_child(p)
	var v := UI.vbox(1)
	p.add_child(v)
	var pts: Dictionary = q.get("personality", {}).get("trait_points", {})
	var parts: Array = []
	for t in pts:
		parts.append("%s+%d" % [UI.TRAIT_NAMES.get(t, t), int(pts[t])])
	v.add_child(UI.label("本季：" + ("　".join(parts) if not parts.is_empty() else "無變化"), "", true))
	var dom: Array = []
	for t in q.get("personality", {}).get("dominant", st.dominant_traits):
		dom.append(UI.TRAIT_NAMES.get(t, t))
	v.add_child(UI.label("主傾向：" + ("、".join(dom) if not dom.is_empty() else "未定") + ("（已定型）" if q.get("personality", {}).get("locked", false) else "")))
	var a_parts: Array = []
	for a in UI.ATTR_IDS:
		a_parts.append("%s%d" % [UI.ATTR_NAMES[a], int(st.get_value("attr." + a))])
	v.add_child(UI.label("　".join(a_parts.slice(0, 3)) + "\n" + "　".join(a_parts.slice(3)), "LabelMuted"))

	body.add_child(UI.label("下一季的教導方針", "LabelMuted"))
	var policies: Dictionary = session.growth.data["personality"]["policies"]
	var row := UI.hbox()
	body.add_child(row)
	for id in policies:
		var b := UI.button(("●" if id == teach else "") + str(policies[id]["name"]), func(): teach = id; rebuild())
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if id == teach:
			b.theme_type_variation = "ButtonMain"
		row.add_child(b)
	body.add_child(UI.label("店規", "LabelMuted"))
	var ipol: Dictionary = session.inn.data["policies"]
	var col := UI.vbox(2)
	body.add_child(col)
	for id in ipol:
		var b := UI.button(("●" if id == inn_policy else "") + str(ipol[id]["name"]), func(): inn_policy = id; rebuild())
		if id == inn_policy:
			b.theme_type_variation = "ButtonMain"
		col.add_child(b)
	body.add_child(UI.spacer())
	var ok := UI.button("就這麼定了", func(): emit_done({"teach": teach, "inn": inn_policy}), "ButtonMain")
	ok.custom_minimum_size = Vector2(0, 20)
	body.add_child(ok)
