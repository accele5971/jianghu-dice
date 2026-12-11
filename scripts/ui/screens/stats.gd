## 徒弟狀態：資質、狀態、關係（只顯示階段名稱）、性格主傾向、武學與招式欄。
extends "res://scripts/ui/screens/screen_base.gd"

const Art = preload("res://scripts/ui/art.gd")


func build() -> void:
	var st = session.state
	header("徒弟狀態")
	var list := scroll_list()
	var pol: String = session.growth.data["personality"]["policies"].get(st.teach_policy, {}).get("name", "")
	var dom: Array = []
	for t in st.dominant_traits:
		dom.append(UI.TRAIT_NAMES.get(t, t))
	# 立繪（有圖時）＋名字、性格、方針、心境
	var top := UI.hbox(4)
	list.add_child(top)
	var por := UI.image(Art.portrait("disciple", "calm"))
	if por != null:
		var frame := UI.panel("PanelSand")
		frame.add_child(por)
		top.add_child(frame)
	var info := UI.vbox(1)
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(info)
	info.add_child(UI.label(session.disciple_name, "LabelTitle"))
	info.add_child(UI.label(session.growth.data["opening_profiles"].get(st.profile_id, {}).get("name", ""), "LabelMuted", true))
	info.add_child(UI.label("性格：%s" % ("、".join(dom) if not dom.is_empty() else "未定")))
	info.add_child(UI.label("方針：%s" % pol))
	info.add_child(UI.icon_label("mood", "心境：%s" % UI.band_name(session.growth.data["mood_bands"], float(st.get_value("state.mood")))))

	var ap := UI.panel()
	list.add_child(ap)
	var av := UI.vbox(1)
	ap.add_child(av)
	for a in UI.ATTR_IDS:
		av.add_child(UI.icon_bar("attr_" + a, UI.ATTR_NAMES[a], float(st.get_value("attr." + a)), 100, UI.C("azure")))
	var hp = UI.bar("氣血", float(st.get_value("state.hp")), 100, UI.C("vermilion"))
	hp.label_width = 39
	av.add_child(hp)
	av.add_child(UI.icon_bar("fatigue", "疲勞", float(st.get_value("state.fatigue")), 100, UI.C("stone")))

	list.add_child(UI.label("關係", "LabelMuted"))
	var rp := UI.panel()
	list.add_child(rp)
	var rv := UI.vbox(0)
	rp.add_child(rv)
	rv.add_child(UI.label("師徒情誼：%s" % _stage_name(int(st.get_value("bond.master")))))
	var g := GridContainer.new()
	g.columns = 2
	rv.add_child(g)
	for npc in UI.NPC_NAMES:
		var l := UI.label("%s %s" % [UI.NPC_NAMES[npc], _stage_name(int(st.get_value("favor." + npc)))])
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		g.add_child(l)

	list.add_child(UI.label("武學", "LabelMuted"))
	var wp := UI.panel()
	list.add_child(wp)
	var wv := UI.vbox(1)
	wp.add_child(wv)
	for id in session.learned_arts():
		var xp := float(st.get_value("art.%s.xp" % id))
		wv.add_child(UI.label("%s　%s（%d）" % [session.arts.get_art(id).get("name", id), session.arts.tier_name(xp), int(xp)]))
	var moves: Array = []
	for mid in session.loadout.get("moves", []):
		moves.append(str(session.arts.get_move(str(mid)).get("name", mid)))
	wv.add_child(UI.label("招式欄：" + "、".join(moves), "LabelMuted", true))
	for id in session.learnable_arts():
		var b := UI.button("研習秘笈《%s》" % session.arts.get_art(id).get("name", id), func(): session.learn_art(id); rebuild(), "ButtonMain")
		wv.add_child(b)


func _stage_name(v: int) -> String:
	var name := ""
	for s in session.growth.data["bond"]["stages"]:
		if v >= int(s["min"]):
			name = s["name"]
	return name
