## 畫面基底：宣紙底色、標題列。子類別覆寫 build()，以 emit_done(值) 回報結果給 main.gd。
extends Control

const UI = preload("res://scripts/ui/ui_kit.gd")

signal done(result)

var main
var session
var args: Dictionary = {}
var body: VBoxContainer


func setup(main_, args_: Dictionary = {}) -> void:
	main = main_
	session = main.session
	args = args_
	rebuild()


func rebuild() -> void:
	for c in get_children():
		remove_child(c)
		c.queue_free()
	UI.fill(self)
	var bg := UI.tiled("bg_paper.png", UI.C("paper"))
	UI.fill(bg)
	add_child(bg)
	var margin := MarginContainer.new()
	UI.fill(margin)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 2)
	add_child(margin)
	body = UI.vbox(2)
	margin.add_child(body)
	build()


func build() -> void:
	pass


## 標題列：深色底、左標題、右側可選的返回鈕。
func header(title: String, back := true, right_text := "") -> void:
	var p := UI.panel("PanelDark")
	body.add_child(p)
	var h := UI.hbox()
	p.add_child(h)
	var l := UI.label(title, "LabelHeader")
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.clip_text = true
	h.add_child(l)
	if right_text != "":
		var r := UI.label(right_text, "LabelLight")
		r.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(r)
	if back:
		var b := UI.button("返回", func(): emit_done(null))
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(b)


func emit_done(result = null) -> void:
	done.emit(result)


func scroll_list() -> VBoxContainer:
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(sc)
	var v := UI.vbox(2)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(v)
	return v
