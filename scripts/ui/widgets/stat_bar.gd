## 數值條：「名稱 ▕████░░▏ 數字」。高 12 px，用於氣血、內力、資質。
extends Control

var label_text := ""
var value := 0.0
var max_value := 100.0
var color := Color.WHITE
var show_number := true
var label_width := 26
var number_width := 30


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


func _draw() -> void:
	var font := get_theme_default_font()
	var fs := get_theme_default_font_size()
	var ink := get_theme_color("ink", "Palette")
	var paper := get_theme_color("paper", "Palette")
	var base_y := int(size.y / 2 + fs * 0.35)
	var lw := label_width if label_text != "" else 0
	if label_text != "":
		draw_string(font, Vector2(0, base_y), label_text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, ink)
	var nw := number_width if show_number else 0
	var bx := lw
	var bw := int(size.x) - lw - nw
	var by := int(size.y / 2) - 3
	draw_rect(Rect2(bx, by, bw, 7), ink)
	draw_rect(Rect2(bx + 1, by + 1, bw - 2, 5), paper)
	var fw := int(round((bw - 2) * clampf(value / max_value, 0.0, 1.0)))
	if fw > 0:
		draw_rect(Rect2(bx + 1, by + 1, fw, 5), color)
	if show_number:
		draw_string(font, Vector2(size.x - nw, base_y), str(int(floor(value))), HORIZONTAL_ALIGNMENT_RIGHT, nw, fs, ink)
