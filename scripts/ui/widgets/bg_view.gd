## 一張背景圖（原尺寸，可裁中央一塊）＋ manifest 建議的動態圖層（bg_fx.gd）。標題畫面、客棧內景用。
##   var v = BgView.make("title.png")                    # 滿版
##   var v = BgView.make("inn_interior_night.png", 176, 112)  # 裁中央 176×112
## 缺檔時 has_art() = false（呼叫端改用暫代版面）。
extends Control

const Art = preload("res://scripts/ui/art.gd")
const BgFx = preload("res://scripts/ui/widgets/bg_fx.gd")

var tex: Texture2D
var fx
var crop := Rect2()
var t := 0.0


static func make(file: String, w := 0, h := 0):
	var v = load("res://scripts/ui/widgets/bg_view.gd").new()
	v.setup(file, w, h)
	return v


func setup(file: String, w := 0, h := 0) -> void:
	tex = Art.tex("bg/" + file)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	if tex == null:
		return
	w = w if w > 0 else tex.get_width()
	h = h if h > 0 else tex.get_height()
	crop = Rect2(maxi(0, (tex.get_width() - w) / 2), maxi(0, (tex.get_height() - h) / 2), mini(w, tex.get_width()), mini(h, tex.get_height()))
	custom_minimum_size = crop.size
	size = crop.size
	fx = BgFx.new(file)
	set_process(not fx.is_empty())


func has_art() -> bool:
	return tex != null


func _process(delta: float) -> void:
	t += delta
	queue_redraw()


func _draw() -> void:
	if tex == null:
		return
	draw_texture_rect_region(tex, Rect2(Vector2.ZERO, crop.size), crop)
	if fx != null:
		fx.draw(self, t, crop.size + crop.position, -crop.position)
