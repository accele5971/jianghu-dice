## 地點插圖（assets/bg/loc_<id>.png，180×140）以原尺寸裁出中央一塊顯示（不縮放），
## 可選：左下角地名牌、徒弟小人在路上原地行走（assets/sprites/disciple_m.png 行走「右」列）。
## 沒有插圖時 has_art() = false，呼叫端應改用純文字版面。
extends Control

const UI = preload("res://scripts/ui/ui_kit.gd")
const Art = preload("res://scripts/ui/art.gd")

var tex: Texture2D
var view_w := 176
var view_h := 96
var walker = null
var t := 0.0
var _crop := Rect2()


static func make(loc_id: String, w: int, h: int, name := "", with_walker := false):
	var v = load("res://scripts/ui/widgets/loc_view.gd").new()
	v.setup(Art.tex("bg/loc_%s.png" % loc_id), w, h, name, with_walker)
	return v


func setup(tex_: Texture2D, w: int, h: int, name := "", with_walker := false) -> void:
	tex = tex_
	view_w = w
	view_h = h
	custom_minimum_size = Vector2(w, h)
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if tex != null:
		var x := maxi(0, (tex.get_width() - w) / 2)
		var y := maxi(0, (tex.get_height() - h) / 2)
		_crop = Rect2(x, y, mini(w, tex.get_width()), mini(h, tex.get_height()))
		if with_walker:
			walker = Art.sheet(Art.DISCIPLE_SPRITE)
		if name != "":
			var p := UI.panel("PanelDark")
			p.add_child(UI.label(name, "LabelLight"))
			p.position = Vector2(2, h - 20)
			add_child(p)
	set_process(walker != null)


func has_art() -> bool:
	return tex != null


func _process(delta: float) -> void:
	t += delta
	queue_redraw()


func _draw() -> void:
	if tex == null:
		return
	draw_texture_rect_region(tex, Rect2(0, 0, _crop.size.x, _crop.size.y), _crop)
	if walker != null:
		var f: Texture2D = walker.walk("right", int(t * walker.fps_walk))
		draw_texture(f, Vector2(int(view_w / 2) - int(walker.anchor.x), view_h - 4 - int(walker.anchor.y)))
	draw_rect(Rect2(0, 0, view_w, view_h), UI.C("ink0"), false)
