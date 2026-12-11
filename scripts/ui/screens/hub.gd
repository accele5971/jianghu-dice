## 主畫面：客棧外景（180×140，滿版）、日期與季節、銀兩、主要數值，以及各畫面的入口。
## args.night = true：夜景（一週進行中、週末結算時由 main.gd 指定）；否則依週次決定（見 ui.md「晝夜」）。
## done 回傳 "schedule" / "inn" / "stats" / "map" / "save" / "title"。
extends "res://scripts/ui/screens/screen_base.gd"

const HubScene = preload("res://scripts/ui/widgets/hub_scene.gd")

var scene


## 晝夜規則：第 1–3 週白天；第 4 週（月底將至，闖蕩前夕）夜晚；一週進行中與週末一律夜晚。
static func is_night(week: int, playing := false) -> bool:
	return playing or week >= 4


func build() -> void:
	var st = session.state
	var night: bool = args.get("night", is_night(session.week()))
	scene = HubScene.new()
	scene.position = Vector2.ZERO
	add_child(scene)
	scene.setup(session, night)
	move_child(scene, 1)  # 底紋之上、版面之下
	# 版面從外景下方開始（body 有 2 px 外距）
	var top_space := UI.spacer(false)
	top_space.custom_minimum_size = Vector2(0, HubScene.H - 2)
	top_space.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_child(top_space)

	# 外景上的日期牌與銀兩（墨色小牌，壓在天空處）
	var date_p := UI.panel("PanelDark")
	date_p.position = Vector2(2, 2)
	add_child(date_p)
	var dh := UI.icon_label("season_" + str(st.get_value("time.season")), UI.date_text(session.month(), session.week()), "LabelLight")
	date_p.add_child(dh)
	var info := UI.hbox()
	body.add_child(info)
	var lv: Dictionary = session.inn.current_level_info(st)
	var inn_l := UI.label("%s　名聲%d" % [lv.get("name", ""), int(st.get_value("inn.fame"))])
	inn_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_child(inn_l)
	info.add_child(UI.icon_label("silver", "%d兩" % int(st.get_value("res.silver")), "LabelGold"))

	var stat_panel := UI.panel("PanelWood")
	body.add_child(stat_panel)
	var sv := UI.vbox(1)
	stat_panel.add_child(sv)
	var hp = UI.bar("氣血", float(st.get_value("state.hp")), 100, UI.C("vermilion"))
	hp.label_width = 39
	hp.number_width = 22
	sv.add_child(hp)
	var fat_name := UI.band_name(session.growth.data["fatigue_bands"], float(st.get_value("state.fatigue")))
	var fb = UI.icon_bar("fatigue", "疲勞", float(st.get_value("state.fatigue")), 100, UI.C("stone"))
	fb.number_width = 22
	sv.add_child(fb)
	var name_row := UI.hbox()
	sv.add_child(name_row)
	name_row.add_child(UI.label(session.disciple_name, "LabelAccent"))
	var mood := float(st.get_value("state.mood"))
	name_row.add_child(UI.icon_label("mood", "心境" + UI.band_name(session.growth.data["mood_bands"], mood)))
	var fl := UI.label(fat_name, "LabelMuted")
	fl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	name_row.add_child(fl)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 4)
	sv.add_child(grid)
	for a in UI.ATTR_IDS:
		var b = UI.icon_bar("attr_" + a, UI.ATTR_NAMES[a], float(st.get_value("attr." + a)), 100, UI.C("azure"))
		b.label_width = 25
		b.number_width = 14
		grid.add_child(b)

	body.add_child(UI.spacer())
	var g := GridContainer.new()
	g.columns = 2
	body.add_child(g)
	var items := [["排定本週", "schedule", "ButtonMain"], ["客棧經營", "inn", "ButtonWood"], ["徒弟狀態", "stats", "ButtonWood"],
		["江湖地圖", "map", "ButtonWood"], ["存檔", "save", "ButtonWood"], ["回標題", "title", "ButtonWood"]]
	for it in items:
		var b := UI.button(it[0], emit_done.bind(it[1]), it[2])
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, 18)
		if session.is_game_over() and it[1] == "schedule":
			b.text = "三年已滿"
			b.disabled = true
		g.add_child(b)
