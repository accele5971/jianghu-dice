## 文字框：說話者立繪（64×96）、代表色名牌、每畫面最多 3 行（由 ink_bridge 切好）、閃爍的 ▼ 前進游標、
## 選項（高亮框＋朱色筆尖指標）、章節插圖（CG，180×140）。
##   await box.show_screen("雷震岳", ["……", "……"], "膽識+2", "lei_zhenyue", "angry")
##   var i = await box.show_choices(["出手", "報信"])
##   box.set_cg(Art.tex("cg/act1_ch06.png"))
## 素材缺檔時：沒有立繪就不顯示（名牌靠左）、名牌退回墨色、游標退回文字 ▼、選項退回平塗框。
extends Control

const UI = preload("res://scripts/ui/ui_kit.gd")
const Art = preload("res://scripts/ui/art.gd")

signal advanced
signal chosen(index: int)

const BOX_H := 112
const BOX_Y := UI.H - BOX_H - 2
const PORTRAIT_X := 4
const TITLE_H := 20

var _dim: Control
var _box: PanelContainer
var _name_plate: PanelContainer
var _name_label: Label
var _portrait: TextureRect
var _cg: TextureRect
var _cg_back: ColorRect
var _text: Label
var _fx: Label
var _arrow: Control
var _arrow_tex: Array = []
var _arrow_rect: TextureRect
var _choices: VBoxContainer
var _title: Label
var _title_panel: PanelContainer
var _waiting_tap := false
var _blink := 0.0
var _choice_sel := 0
var _choice_buttons: Array = []
var _mark: TextureRect
## 目前的說話者 id 與表情（測試、截圖用）。
var speaker_id := ""
var expression := ""


func _ready() -> void:
	_build()


## 建立子節點（_ready 時；測試在場景樹尚未運轉時也可直接呼叫公開方法，會先補建）。
func _build() -> void:
	if _box != null:
		return
	UI.fill(self)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false

	# 壓暗：棋盤抖色（不產生色盤外的半透明色）；缺檔退回半透明墨色
	_dim = UI.tiled("dim_checker.png", Color(UI.C("ink"), 0.55))
	UI.fill(_dim)
	_dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_dim)

	# 插圖底：墨色鋪滿標題列到對話框之間，避免下方畫面從壓暗棋盤透出、與插圖混在一起
	_cg_back = ColorRect.new()
	_cg_back.color = UI.C("ink1")
	_cg_back.position = Vector2(0, 0)
	_cg_back.size = Vector2(UI.W, UI.H)
	_cg_back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cg_back.visible = false
	add_child(_cg_back)

	_cg = TextureRect.new()
	_cg.position = Vector2(0, TITLE_H)
	_cg.stretch_mode = TextureRect.STRETCH_KEEP
	_cg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cg.visible = false
	add_child(_cg)

	_title_panel = UI.panel("PanelDark")
	_title_panel.position = Vector2(0, 0)
	_title_panel.size = Vector2(UI.W, TITLE_H)
	_title_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_title_panel)
	_title = UI.label("", "LabelHeader")
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.clip_text = true
	_title_panel.add_child(_title)

	_portrait = TextureRect.new()
	_portrait.stretch_mode = TextureRect.STRETCH_KEEP
	_portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_portrait.visible = false
	add_child(_portrait)

	_box = UI.panel("PanelDialogue")
	_box.position = Vector2(2, BOX_Y)
	_box.size = Vector2(UI.W - 4, BOX_H)
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_box)
	var v := UI.vbox(1)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box.add_child(v)
	_text = UI.label("", "", true)
	_text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_text.custom_minimum_size = Vector2(UI.W - 18, 80)
	v.add_child(_text)
	var foot := UI.hbox()
	v.add_child(foot)
	_fx = UI.label("", "LabelAccent")
	_fx.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_fx.clip_text = true
	foot.add_child(_fx)
	_arrow_tex = [Art.ui("cursor_0.png"), Art.ui("cursor_1.png")]
	if _arrow_tex[0] != null and _arrow_tex[1] != null:
		_arrow_rect = TextureRect.new()
		_arrow_rect.texture = _arrow_tex[0]
		_arrow_rect.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
		_arrow_rect.custom_minimum_size = Vector2(7, 12)
		_arrow = _arrow_rect
	else:
		_arrow = UI.label("▼")
	_arrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	foot.add_child(_arrow)

	_name_plate = UI.panel("PanelDark")
	_name_plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_name_plate)
	_name_label = UI.label("", "LabelLight")
	_name_plate.add_child(_name_label)

	_choices = UI.vbox(3)
	_choices.position = Vector2(6, 46)
	_choices.size = Vector2(UI.W - 12, 0)
	add_child(_choices)
	var mt := Art.ui("choice_mark.png")
	if mt != null:
		_mark = TextureRect.new()
		_mark.texture = mt
		_mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_mark.visible = false
		add_child(_mark)


func _process(delta: float) -> void:
	if _waiting_tap:
		_blink += delta
		if _arrow_rect != null:
			# 兩格上下跳動＋短暫消失（閃爍）
			_arrow_rect.texture = _arrow_tex[int(_blink * 3.0) % 2]
			_arrow_rect.modulate.a = 1.0 if fmod(_blink, 1.2) < 1.0 else 0.0
		else:
			_arrow.visible = fmod(_blink, 0.8) < 0.5
	if _mark != null and _mark.visible and _choice_sel < _choice_buttons.size():
		var b: Control = _choice_buttons[_choice_sel]
		if is_instance_valid(b):
			var nudge := 1 if fmod(Time.get_ticks_msec() / 1000.0, 0.8) < 0.4 else 0
			_mark.position = Vector2(b.global_position.x - 4 + nudge, b.global_position.y + int((b.size.y - _mark.size.y) / 2))


func open(title := "") -> void:
	_build()
	visible = true
	_title.text = title
	_title_panel.visible = title != ""
	_box.visible = false
	_name_plate.visible = false
	_portrait.visible = false
	_clear_choices()


func close() -> void:
	visible = false
	_waiting_tap = false
	_clear_choices()
	set_cg(null)


## 章節插圖：null = 收起。
func set_cg(tex: Texture2D) -> void:
	_build()
	_cg.texture = tex
	_cg.visible = tex != null
	_cg_back.visible = tex != null


func has_cg() -> bool:
	return _cg.visible


## speaker：顯示名稱；speaker_id_：Ink 的 # speaker: id（立繪與名牌色用）；expr：表情（預設 calm）。
func show_screen(speaker: String, lines: Array, fx := "", speaker_id_ := "", expr := "") -> void:
	_build()
	visible = true
	_clear_choices()
	_box.visible = true
	speaker_id = speaker_id_
	expression = expr if expr != "" else "calm"
	_set_speaker(speaker, speaker_id_)
	_text.text = "\n".join(lines)
	_fx.text = fx
	_arrow.visible = true
	_waiting_tap = true
	_blink = 0.0
	await advanced


func _set_speaker(speaker: String, id: String) -> void:
	var tex: Texture2D = Art.portrait(id, expression) if id != "" else null
	_portrait.texture = tex
	_portrait.visible = tex != null
	if tex != null:
		# 立繪底邊是裁切邊：壓在文字框上緣之下 3 px
		_portrait.position = Vector2(PORTRAIT_X, BOX_Y + 3 - tex.get_height())
		_portrait.size = tex.get_size()
	_name_plate.visible = speaker != ""
	_name_label.text = speaker
	var plate: Texture2D = Art.nameplate(id) if id != "" else Art.ui("nameplate_default.png")
	if plate != null:
		var s := StyleBoxTexture.new()
		s.texture = plate
		s.texture_margin_left = 5
		s.texture_margin_right = 4
		s.texture_margin_top = 4
		s.texture_margin_bottom = 4
		s.content_margin_left = 7
		s.content_margin_right = 4
		s.content_margin_top = 1
		s.content_margin_bottom = 1
		_name_plate.add_theme_stylebox_override("panel", s)
		_name_label.add_theme_color_override("font_color", Art.nameplate_text_color(id, UI.C("paper4")))
	var x := PORTRAIT_X + 64 + 2 if tex != null else 6
	_name_plate.reset_size()
	_name_plate.position = Vector2(x, BOX_Y - 12)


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
	_build()
	visible = true
	_waiting_tap = false
	_clear_choices()
	_box.visible = not prompt_lines.is_empty()
	_name_plate.visible = false
	_portrait.visible = false
	if not prompt_lines.is_empty():
		_text.text = "\n".join(prompt_lines)
		_fx.text = ""
		_arrow.visible = false
	for i in choices.size():
		var b := UI.button(str(choices[i]), _on_choice.bind(i), "ButtonChoice")
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size = Vector2(UI.W - 12, 18)
		b.mouse_entered.connect(_highlight.bind(i))
		b.button_down.connect(_highlight.bind(i))
		_choices.add_child(b)
		_choice_buttons.append(b)
	_choices.reset_size()
	_highlight(0)
	var idx: int = await chosen
	_clear_choices()
	return idx


## 選項高亮：以選項框樣式＋左側筆尖標出目前選中的一項（鍵盤上下、滑鼠滑過、按下）。
func _highlight(i: int) -> void:
	_choice_sel = i
	for k in _choice_buttons.size():
		var b: Button = _choice_buttons[k]
		if k == i:
			b.add_theme_stylebox_override("normal", b.get_theme_stylebox("hover"))
		else:
			b.remove_theme_stylebox_override("normal")
	if _mark != null:
		_mark.visible = not _choice_buttons.is_empty()


func selected_choice() -> int:
	return _choice_sel


func _on_choice(i: int) -> void:
	chosen.emit(i)


func _clear_choices() -> void:
	_choice_buttons.clear()
	if _mark != null:
		_mark.visible = false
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
	if not visible:
		return
	if _waiting_tap and event.is_action_pressed("ui_accept"):
		_tap()
	elif not _choice_buttons.is_empty():
		if event.is_action_pressed("ui_down"):
			_highlight((_choice_sel + 1) % _choice_buttons.size())
		elif event.is_action_pressed("ui_up"):
			_highlight((_choice_sel - 1 + _choice_buttons.size()) % _choice_buttons.size())
		elif event.is_action_pressed("ui_accept"):
			_on_choice(_choice_sel)


func _tap() -> void:
	_waiting_tap = false
	_arrow.visible = false
	advanced.emit()
