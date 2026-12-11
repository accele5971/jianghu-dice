## 文字框：說話者名牌、每畫面最多 3 行（由 ink_bridge 切好）、點一下繼續、選項清單。
##   await box.show_screen("雷震岳", ["……", "……"], "膽識+2")
##   var i = await box.show_choices(["出手", "報信"])
extends Control

const UI = preload("res://scripts/ui/ui_kit.gd")

signal advanced
signal chosen(index: int)

const BOX_H := 112

var _dim: ColorRect
var _box: PanelContainer
var _name_plate: PanelContainer
var _name_label: Label
var _text: Label
var _fx: Label
var _arrow: Label
var _choices: VBoxContainer
var _title: Label
var _title_panel: PanelContainer
var _waiting_tap := false
var _blink := 0.0


func _ready() -> void:
	UI.fill(self)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false

	_dim = UI.color_rect(Color(UI.C("ink"), 0.55))
	UI.fill(_dim)
	_dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_dim)

	_title_panel = UI.panel("PanelDark")
	_title_panel.position = Vector2(0, 20)
	_title_panel.size = Vector2(UI.W, 18)
	_title_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_title_panel)
	_title = UI.label("", "LabelLight")
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title_panel.add_child(_title)

	_box = UI.panel()
	_box.position = Vector2(2, UI.H - BOX_H - 2)
	_box.size = Vector2(UI.W - 4, BOX_H)
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_box)
	var v := UI.vbox(1)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box.add_child(v)
	_text = UI.label("", "", true)
	_text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_text.custom_minimum_size = Vector2(UI.W - 12, 82)
	v.add_child(_text)
	var foot := UI.hbox()
	v.add_child(foot)
	_fx = UI.label("", "LabelAccent")
	_fx.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_fx.clip_text = true
	foot.add_child(_fx)
	_arrow = UI.label("▼")
	foot.add_child(_arrow)

	_name_plate = UI.panel("PanelDark")
	_name_plate.position = Vector2(4, UI.H - BOX_H - 17)
	_name_plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_name_plate)
	_name_label = UI.label("", "LabelLight")
	_name_plate.add_child(_name_label)

	_choices = UI.vbox(3)
	_choices.position = Vector2(6, 46)
	_choices.size = Vector2(UI.W - 12, 0)
	add_child(_choices)


func _process(delta: float) -> void:
	if _waiting_tap:
		_blink += delta
		_arrow.visible = fmod(_blink, 0.8) < 0.5


func open(title := "") -> void:
	visible = true
	_title.text = title
	_title_panel.visible = title != ""
	_box.visible = false
	_name_plate.visible = false
	_clear_choices()


func close() -> void:
	visible = false
	_waiting_tap = false
	_clear_choices()


func show_screen(speaker: String, lines: Array, fx := "") -> void:
	visible = true
	_clear_choices()
	_box.visible = true
	_name_plate.visible = speaker != ""
	_name_label.text = speaker
	_text.text = "\n".join(lines)
	_fx.text = fx
	_arrow.visible = true
	_waiting_tap = true
	_blink = 0.0
	await advanced


## 單段說明文字（自動依 3 行切頁）。
func say(text: String, speaker := "", fx := "") -> void:
	var chunks: Array = []
	for para in text.split("\n"):
		chunks.append(para)
	var page: Array = []
	for c in chunks:
		page.append(c)
		if page.size() >= 3:
			await show_screen(speaker, page, fx)
			page = []
	if not page.is_empty():
		await show_screen(speaker, page, fx)


func show_choices(choices: Array, prompt_lines: Array = []) -> int:
	visible = true
	_waiting_tap = false
	_clear_choices()
	_box.visible = not prompt_lines.is_empty()
	_name_plate.visible = false
	if not prompt_lines.is_empty():
		_text.text = "\n".join(prompt_lines)
		_fx.text = ""
		_arrow.visible = false
	for i in choices.size():
		var b := UI.button(str(choices[i]), _on_choice.bind(i), "ButtonCard")
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size = Vector2(UI.W - 12, 18)
		_choices.add_child(b)
	_choices.reset_size()
	var idx: int = await chosen
	_clear_choices()
	return idx


func _on_choice(i: int) -> void:
	chosen.emit(i)


func _clear_choices() -> void:
	for c in _choices.get_children():
		c.queue_free()
		_choices.remove_child(c)


func _gui_input(event: InputEvent) -> void:
	if not _waiting_tap:
		return
	var tap: bool = (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT) \
		or (event is InputEventScreenTouch and event.pressed)
	if tap:
		accept_event()
		_tap()


func _unhandled_input(event: InputEvent) -> void:
	if visible and _waiting_tap and event.is_action_pressed("ui_accept"):
		_tap()


func _tap() -> void:
	_waiting_tap = false
	_arrow.visible = false
	advanced.emit()
