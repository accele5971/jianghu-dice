## 過招場景（暫代像素圖）：對手在右上、徒弟在左下，各一個平塗小人。出招時閃一下該招類別的顏色。
extends Control

const UI = preload("res://scripts/ui/ui_kit.gd")

var enemy_boss := false
var flash_a := ""
var flash_b := ""
var flash_t := 0.0
var t := 0.0
var terrain := "desert"


func flash(cls_a: String, cls_b: String) -> void:
	flash_a = cls_a
	flash_b = cls_b
	flash_t = 0.6
	queue_redraw()


func _process(delta: float) -> void:
	t += delta
	if flash_t > 0.0:
		flash_t -= delta
	queue_redraw()


func _figure(x: int, y: int, body: Color, scale_px: int, facing_left: bool, bob: int, accent: Color) -> void:
	var s := scale_px
	# 頭
	draw_rect(Rect2(x + 2 * s, y + bob, 3 * s, 3 * s), UI.C("paper"))
	draw_rect(Rect2(x + 2 * s, y + bob, 3 * s, 1 * s), UI.C("ink"))
	# 身
	draw_rect(Rect2(x + 1 * s, y + 3 * s + bob, 5 * s, 5 * s), body)
	# 腰帶
	draw_rect(Rect2(x + 1 * s, y + 6 * s + bob, 5 * s, 1 * s), accent)
	# 腿
	draw_rect(Rect2(x + 1 * s, y + 8 * s, 2 * s, 3 * s), UI.C("ink"))
	draw_rect(Rect2(x + 4 * s, y + 8 * s, 2 * s, 3 * s), UI.C("ink"))
	# 兵器
	var hx := x - 3 * s if facing_left else x + 6 * s
	draw_rect(Rect2(hx, y + 4 * s + bob, 3 * s, 1 * s), UI.C("stone"))


func _draw() -> void:
	var w := int(size.x)
	var h := int(size.y)
	draw_rect(Rect2(0, 0, w, h), UI.C("sand"))
	draw_rect(Rect2(0, h - 18, w, 18), UI.C("paper"))
	for i in 6:
		draw_rect(Rect2(i * 34 + int(fmod(t * 6.0, 34.0)), h - 12, 6, 1), UI.C("stone"))
	var bob := 1 if int(t * 2.0) % 2 == 0 else 0
	var ex := w - 46
	var ey := 6
	if flash_t > 0.0 and flash_b != "":
		draw_rect(Rect2(ex - 8, ey - 2, 36, 40), Color(UI.class_color(flash_b), 0.5))
	_figure(ex, ey, UI.C("night") if not enemy_boss else UI.C("vermilion"), 3, true, bob, UI.C("vermilion") if not enemy_boss else UI.C("ink"))
	var px := 18
	var py := h - 50
	if flash_t > 0.0 and flash_a != "":
		draw_rect(Rect2(px - 6, py - 2, 36, 40), Color(UI.class_color(flash_a), 0.5))
	_figure(px, py, UI.C("azure"), 3, false, 1 - bob, UI.C("paper"))
	draw_rect(Rect2(0, 0, w, h), UI.C("ink"), false)
