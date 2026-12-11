## 徒弟狀態：資質、狀態、關係（只顯示階段名稱）、性格主傾向、武學與招式欄。
extends "res://scripts/ui/screens/screen_base.gd"


func build() -> void:
	var st = session.state
	header("徒弟狀態")
	var list := scroll_list()
	var pol: String = session.growth.data["personality"]["policies"].get(st.teach_policy, {}).get("name", "")
	var dom: Array = []
	for t in st.dominant_traits:
		dom.append(UI.TRAIT_NAMES.get(t, t))
	list.add_child(UI.label("%s　%s" % [session.disciple_name, session.growth.data["opening_profiles"].get(st.profile_id, {}).get("name", "")], "", true))
	list.add_child(UI.label("性格：%s　方針：%s" % ["、".join(dom) if not dom.is_empty() else "未定", pol]))

	var ap := UI.panel()
	list.add_child(ap)
	var av := UI.vbox(1)
	ap.add_child(av)
	for a in UI.ATTR_IDS:
		av.add_child(UI.bar(UI.ATTR_NAMES[a], float(st.get_value("attr." + a)), 100, UI.C("azure")))
	av.add_child(UI.bar("氣血", float(st.get_value("state.hp")), 100, UI.C("vermilion")))
	av.add_child(UI.bar("疲勞", float(st.get_value("state.fatigue")), 100, UI.C("stone")))
	av.add_child(UI.label("心境：%s" % UI.band_name(session.growth.data["mood_bands"], float(st.get_value("state.mood")))))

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
