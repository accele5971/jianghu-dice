## 過招畫面（疊加層）：雙方氣血與內力、對手的起勢描寫（清楚／模糊）、4 招 + 守勢 + 點到為止。
## args：{"combat": 已 start 的 Combat, "title": 可選}。done 回傳 combat.get_result()。
extends "res://scripts/ui/screens/screen_base.gd"

const DuelView = preload("res://scripts/ui/widgets/duel_view.gd")

var combat
var view: Dictionary = {}
var phase := "choose"   # choose | result | over
var assist_on := false
var result_lines: Array = []
var _last_classes := {}

var _enemy_hp
var _enemy_inner
var _player_hp
var _player_inner
var _scene
var _text: Label
var _text_panel: PanelContainer
var _buttons: Array = []


func build() -> void:
	combat = args["combat"]
	if view.is_empty() and not combat.is_over():
		view = combat.begin_round()
	var a: Dictionary = combat.fighter("a")
	var b: Dictionary = combat.fighter("b")

	var top := UI.panel("PanelDark")
	body.add_child(top)
	var th := UI.hbox()
	top.add_child(th)
	var en := UI.label(str(b.get("name", "")) + ("　頭目" if b.get("boss", false) else ""), "LabelLight")
	en.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	th.add_child(en)
	th.add_child(UI.label("第%d回合" % combat.round_no, "LabelLight"))

	_enemy_hp = UI.bar("氣血", float(b["hp"]), float(b["max_hp"]), UI.C("vermilion"))
	_enemy_inner = UI.bar("內力", float(b["inner"]), float(b["max_inner"]), UI.C("azure"))
	body.add_child(_enemy_hp)
	body.add_child(_enemy_inner)

	_scene = DuelView.new()
	_scene.custom_minimum_size = Vector2(0, 40)
	_scene.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scene.enemy_boss = bool(b.get("boss", false))
	body.add_child(_scene)
	if not _last_classes.is_empty():
		_scene.flash(_last_classes.get("a", ""), _last_classes.get("b", ""))

	_text_panel = UI.panel()
	_text_panel.custom_minimum_size = Vector2(0, 58)
	_text_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_text_panel.gui_input.connect(_on_text_input)
	body.add_child(_text_panel)
	var tv := UI.vbox(1)
	tv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_text_panel.add_child(tv)
	if phase == "choose":
		var tag := UI.label("", "LabelAccent")
		if view.get("clear", false):
			var cls: String = view.get("opponent_class", "")
			tag.text = "看清了：【%s】%s" % [UI.CLASS_NAMES.get(cls, cls), view.get("opponent_move_name", "")]
			tag.add_theme_color_override("font_color", UI.class_color(cls))
		else:
			tag.text = "看不真切……"
			tag.theme_type_variation = "LabelMuted"
		tv.add_child(tag)
	_text = UI.label("", "", true)
	_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tv.add_child(_text)
	match phase:
		"choose":
			_text.text = str(view.get("text", ""))
		"result":
			_text.text = "\n".join(result_lines)
		"over":
			_text.text = "\n".join(result_lines)

	var me := UI.hbox()
	body.add_child(me)
	var pn := UI.label(str(a.get("name", "")), "LabelAccent")
	me.add_child(pn)
	var bars := UI.vbox(0)
	bars.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	me.add_child(bars)
	_player_hp = UI.bar("氣血", float(a["hp"]), float(a["max_hp"]), UI.C("vermilion"))
	_player_inner = UI.bar("內力", float(a["inner"]), float(a["max_inner"]), UI.C("azure"))
	bars.add_child(_player_hp)
	bars.add_child(_player_inner)

	if phase == "over":
		var r: Dictionary = combat.get_result()
		var verdict := "勝" if r["won"] else ("平手" if r["winner"] == "draw" else "敗")
		var how: String = {"ko": "", "spared": "（點到為止）", "yield": "（認輸）", "timeout": "（久戰不下）"}.get(r["outcome"], "")
		var vrow := UI.hbox(4)
		vrow.alignment = BoxContainer.ALIGNMENT_CENTER
		body.add_child(vrow)
		vrow.add_child(UI.label(verdict, "LabelTitle"))
		if how != "":
			var hl := UI.label(how, "LabelMuted")
			hl.size_flags_vertical = Control.SIZE_SHRINK_END
			vrow.add_child(hl)
		var fin := UI.button("收招", func(): emit_done(combat.get_result()), "ButtonMain")
		fin.custom_minimum_size = Vector2(0, 20)
		body.add_child(fin)
		return

	if phase == "result":
		var cont := UI.button("繼續　▼", _next_round, "ButtonMain")
		cont.custom_minimum_size = Vector2(0, 20)
		body.add_child(cont)
		return

	var grid := GridContainer.new()
	grid.columns = 2
	body.add_child(grid)
	_buttons.clear()
	var moves: Array = view.get("moves", [])
	for i in 4:
		var b2: Button
		if i < moves.size():
			var m: Dictionary = moves[i]
			b2 = UI.button("%s\n%s 威%d 耗%d" % [m["name"], m["class_name"], int(m["power"]), int(m["cost"])],
				_act.bind({"move": m["id"]}))
			b2.disabled = not m.get("affordable", true)
			b2.add_theme_color_override("font_color", UI.class_color(m["class"]).darkened(0.35))
		else:
			b2 = UI.button("（空）\n未解鎖")
			b2.disabled = true
		b2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b2.custom_minimum_size = Vector2(0, 28)
		b2.clip_text = true
		grid.add_child(b2)
		_buttons.append(b2)
	var row := UI.hbox()
	body.add_child(row)
	var guard := UI.button("守勢", _act.bind({"guard": true}))
	var spare := UI.button("點到為止", _act.bind({"spare": true}))
	spare.disabled = not view.get("can_spare", false)
	var give := UI.button("認輸", _act.bind({"yield": true}))
	for x in [guard, spare]:
		x.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(x)
		_buttons.append(x)
	if view.get("can_assist", false):
		var asb := UI.button("同行出手" if not assist_on else "同行●", _toggle_assist)
		row.add_child(asb)
		_buttons.append(asb)
	row.add_child(give)
	_buttons.append(give)


func _act(action: Dictionary) -> void:
	if phase != "choose":
		return
	var act := action.duplicate()
	if assist_on and view.get("can_assist", false):
		act["assist"] = true
		assist_on = false
	var summary: Dictionary = combat.resolve_round(act)
	var lines: Array = summary.get("lines", [])
	result_lines = []
	for i in range(0, maxi(0, lines.size() - 1)):
		if str(lines[i]) != "":
			result_lines.append(str(lines[i]))
	_last_classes = summary.get("classes", {})
	phase = "over" if combat.is_over() else "result"
	rebuild()


func _toggle_assist() -> void:
	assist_on = not assist_on
	rebuild()


func _on_text_input(event: InputEvent) -> void:
	var tap: bool = (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT) \
		or (event is InputEventScreenTouch and event.pressed)
	if tap and phase == "result":
		_next_round()


func _unhandled_input(event: InputEvent) -> void:
	if phase == "result" and event.is_action_pressed("ui_accept"):
		_next_round()


func _next_round() -> void:
	view = combat.begin_round()
	phase = "choose"
	result_lines = []
	rebuild()
