## 主畫面：客棧外觀、日期與季節、主要數值、銀兩，以及各畫面的入口。
## done 回傳 "schedule" / "inn" / "stats" / "map" / "save" / "title"。
extends "res://scripts/ui/screens/screen_base.gd"

const InnView = preload("res://scripts/ui/widgets/inn_view.gd")


func build() -> void:
	var st = session.state
	var top := UI.panel("PanelDark")
	body.add_child(top)
	var th := UI.hbox()
	top.add_child(th)
	var date := UI.label(UI.date_text(session.month(), session.week()), "LabelLight")
	date.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	th.add_child(date)

	var view = InnView.new()
	view.custom_minimum_size = Vector2(0, 104)
	body.add_child(view)
	view.setup(session)

	var info := UI.hbox()
	body.add_child(info)
	var lv: Dictionary = session.inn.current_level_info(st)
	var inn_l := UI.label("%s　名聲%d" % [lv.get("name", ""), int(st.get_value("inn.fame"))])
	inn_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_child(inn_l)
	var silver := UI.label("銀%d" % int(st.get_value("res.silver")), "LabelAccent")
	info.add_child(silver)

	var stat_panel := UI.panel()
	body.add_child(stat_panel)
	var sv := UI.vbox(1)
	stat_panel.add_child(sv)
	sv.add_child(UI.bar("氣血", float(st.get_value("state.hp")), 100, UI.C("vermilion")))
	sv.add_child(UI.bar("疲勞", float(st.get_value("state.fatigue")), 100, UI.C("stone")))
	var mood := float(st.get_value("state.mood"))
	var fat_name := UI.band_name(session.growth.data["fatigue_bands"], float(st.get_value("state.fatigue")))
	var mood_name := UI.band_name(session.growth.data["mood_bands"], mood)
	sv.add_child(UI.label("%s　心境%s　%s" % [session.disciple_name, mood_name, fat_name]))
	var grid := GridContainer.new()
	grid.columns = 2
	sv.add_child(grid)
	for a in UI.ATTR_IDS:
		var b = UI.bar(UI.ATTR_NAMES[a], float(st.get_value("attr." + a)), 100, UI.C("azure"))
		b.number_width = 18
		grid.add_child(b)

	body.add_child(UI.spacer())
	var g := GridContainer.new()
	g.columns = 2
	body.add_child(g)
	var items := [["排定本週", "schedule", "ButtonMain"], ["客棧經營", "inn", ""], ["徒弟狀態", "stats", ""],
		["江湖地圖", "map", ""], ["存檔", "save", ""], ["回標題", "title", ""]]
	for it in items:
		var b := UI.button(it[0], emit_done.bind(it[1]), it[2])
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, 18)
		if session.is_game_over() and it[1] == "schedule":
			b.text = "三年已滿"
			b.disabled = true
		g.add_child(b)
