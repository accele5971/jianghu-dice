## 數值條：「[圖示] 名稱 ▕████░░▏ 數字」。高 12 px，用於氣血、內力、資質。
## 有 assets/ui/bar_frame.png、bar_fill_<色>.png 時用墨框凹槽＋2 色調填色與高光；缺檔時退回平塗。
extends Control

const Art = preload("res://scripts/ui/art.gd")

var label_text := ""
var value := 0.0
var max_value := 100.0
var color := Color.WHITE
var fill := ""            # red / blue / gold / grey / green / teal；空字串 = 依 color 推斷
var icon: Texture2D = null
var show_number := true
var label_width := 26
var number_width := 30
var bar_height := 7

static var _frame_box: StyleBox = null
static var _frame_checked := false


func setup(t: String, v: float, m: float, c: Color, num := true) -> void:
	label_text = t
	value = v
	max_value = maxf(1.0, m)
	color = c
	show_number = num
	custom_minimum_size = Vector2(0, 12)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	queue_redraw()


func set_value(v: float, m := -1.0) -> void:
	value = v
	if m > 0.0:
		max_value = m
	queue_redraw()


func set_icon(t: Texture2D) -> void:
	icon = t
	queue_redraw()


func _fill_name() -> String:
	if fill != "":
		return fill
	var best := "grey"
	var best_d := 99.0
	for pair in [["red", "vermilion"], ["blue", "azure"], ["gold", "gamboge"], ["grey", "stone"]]:
		var pc := get_theme_color(pair[1], "Palette")
		var d := absf(pc.r - color.r) + absf(pc.g - color.g) + absf(pc.b - color.b)
		if d < best_d:
			best_d = d
			best = pair[0]
	return best


static func frame_box() -> StyleBox:
	if not _frame_checked:
		_frame_checked = true
		var t := Art.ui("bar_frame.png")
		if t != null:
			var s := StyleBoxTexture.new()
			s.texture = t
			s.texture_margin_left = 2
			s.texture_margin_right = 2
			s.texture_margin_top = 2
			s.texture_margin_bottom = 2
			s.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_TILE
			s.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_TILE
			_frame_box = s
	return _frame_box


## 在 rect 內畫一條數值條（其他元件也可用，例如過招場景頭上的小氣血條）。
static func draw_bar(ci: CanvasItem, rect: Rect2i, ratio: float, fill_name: String, flat_color: Color, ink: Color, trough: Color) -> void:
	var fb := frame_box()
	var tex := Art.ui("bar_fill_%s.png" % fill_name)
	var inner := Rect2i(rect.position + Vector2i(1, 1), rect.size - Vector2i(2, 2))
	var fw := int(round(inner.size.x * clampf(ratio, 0.0, 1.0)))
	if fb != null and tex != null:
		fb.draw(ci.get_canvas_item(), Rect2(rect))
		if fw > 0:
			var fy := inner.position.y + (inner.size.y - tex.get_height()) / 2
			ci.draw_texture_rect(tex, Rect2(inner.position.x, fy, fw, mini(inner.size.y, tex.get_height())), true)
	else:
		ci.draw_rect(Rect2(rect), ink)
		ci.draw_rect(Rect2(inner), trough)
		if fw > 0:
			ci.draw_rect(Rect2(inner.position.x, inner.position.y, fw, inner.size.y), flat_color)


func _draw() -> void:
	var font := get_theme_default_font()
	var fs := get_theme_default_font_size()
	var ink := get_theme_color("ink", "Palette")
	var base_y := int(size.y / 2 + fs * 0.35)
	var x := 0
	if icon != null:
		draw_texture(icon, Vector2(0, int((size.y - icon.get_height()) / 2)))
		x += icon.get_width() + 1
	var lw := label_width if label_text != "" else 0
	if label_text != "":
		draw_string(font, Vector2(x, base_y), label_text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, ink)
	var nw := number_width if show_number else 0
	var bx := x + lw
	var bw := int(size.x) - bx - nw
	var by := int((size.y - bar_height) / 2)
	draw_bar(self, Rect2i(bx, by, bw, bar_height), value / max_value, _fill_name(), color, ink, get_theme_color("paper4", "Palette"))
	if show_number:
		draw_string(font, Vector2(size.x - nw, base_y), str(int(floor(value))), HORIZONTAL_ALIGNMENT_RIGHT, nw, fs, ink)
