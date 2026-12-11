## 招式 Cut-in 播放器（全畫面疊加層）。
##   await player.play({side, name, cls, yuanman, sec, portrait_id})
## 演出：棋盤抖色壓暗 → 水墨帶斜向刷入（cutin_band_0..3）→ 角色特寫（assets/cutin/<id>.png，對手版水平翻轉）滑入
##       → 16 px 招式名＋類別朱印（圓滿另蓋「圓滿」圓印）→ 停留（速度線、墨點飛濺）→ 刷出。點擊跳過。
## 缺檔：沒有特寫就只有水墨帶與招式名；沒有水墨帶就用墨色平塗帶。所有位移都是整數像素、不縮放。
extends Control

const UI = preload("res://scripts/ui/ui_kit.gd")
const Art = preload("res://scripts/ui/art.gd")

signal finished

const BAND_H := 56
const BAND_Y := 112
const IN_SEC := 0.18
const OUT_SEC := 0.16

var spec: Dictionary = {}
var t := 0.0
var playing := false
var _band: Array = []
var _speed: Array = []
var _ink: Array = []
var _portrait: Texture2D
var _seal: Texture2D
var _seal_yuanman: Texture2D
var _dim: Texture2D
var _title_font: Font


func _ready() -> void:
	UI.fill(self)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	_band = Art.frames("ui/cutin_band")
	_speed = Art.frames("ui/cutin_speed")
	_ink = Art.frames("ui/cutin_ink")
	_dim = Art.ui("dim_checker.png")
	_seal_yuanman = Art.ui("seal_yuanman.png")
	var th := UI.theme()
	_title_font = th.get_font("font", "LabelTitle")
	set_process(false)


func play(s: Dictionary) -> void:
	spec = s
	t = 0.0
	playing = true
	visible = true
	_portrait = Art.cutin(str(s.get("portrait_id", "")))
	_seal = Art.ui("seal_%s.png" % str(s.get("cls", ""))) if str(s.get("cls", "")) != "" else null
	set_process(true)
	queue_redraw()
	await finished


## 停在第 sec 秒的畫面（截圖用）。
func pose(s: Dictionary, sec: float) -> void:
	spec = s
	_portrait = Art.cutin(str(s.get("portrait_id", "")))
	_seal = Art.ui("seal_%s.png" % str(s.get("cls", "")))
	t = sec
	playing = true
	visible = true
	set_process(false)
	queue_redraw()


func skip() -> void:
	if not playing:
		return
	playing = false
	visible = false
	set_process(false)
	finished.emit()


func duration() -> float:
	return float(spec.get("sec", 1.0))


func _process(delta: float) -> void:
	t += delta
	if t >= duration():
		skip()
		return
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	var tap: bool = (event is InputEventMouseButton and event.pressed) or (event is InputEventScreenTouch and event.pressed)
	if tap and playing:
		accept_event()
		skip()


func _unhandled_input(event: InputEvent) -> void:
	if playing and event.is_action_pressed("ui_accept"):
		skip()


func _draw() -> void:
	if not playing:
		return
	var dur := duration()
	var flip: bool = spec.get("side", "a") == "b"
	# 壓暗
	if _dim != null:
		draw_texture_rect(_dim, Rect2(0, 0, UI.W, UI.H), true)
	else:
		draw_rect(Rect2(0, 0, UI.W, UI.H), Color(UI.C("ink0"), 0.5))
	# 水墨帶：刷入（0..IN_SEC）、停留、刷出（倒放）
	var out_t := t - (dur - OUT_SEC)
	var band_tex: Texture2D = null
	var band_idx := 3
	if t < IN_SEC:
		band_idx = clampi(int(t / IN_SEC * 4.0), 0, 3)
	elif out_t > 0.0:
		band_idx = clampi(3 - int(out_t / OUT_SEC * 4.0), 0, 3)
	var band_w := int(UI.W * (band_idx + 1) / 4.0)
	if _band.size() >= 4:
		band_tex = _band[band_idx]
		_draw_maybe_flipped(band_tex, Vector2(0, BAND_Y), flip, UI.W)
	else:
		var x0 := 0 if not flip else UI.W - band_w
		draw_rect(Rect2(x0, BAND_Y + 4, band_w, BAND_H - 8), UI.C("ink1"))
		draw_rect(Rect2(x0, BAND_Y + 4, band_w, 1), UI.C("vermilion2"))
	if t < IN_SEC * 0.6 or out_t > OUT_SEC * 0.5:
		return
	# 速度線
	if not _speed.is_empty():
		_draw_maybe_flipped(_speed[int(t * 12.0) % _speed.size()], Vector2(0, BAND_Y), flip, UI.W)
	# 特寫滑入：0.1 秒內由畫面外滑到定位（整數像素）
	var slide := clampf((t - IN_SEC * 0.6) / 0.12, 0.0, 1.0)
	if _portrait != null:
		var pw := _portrait.get_width()
		var px := 4 if not flip else UI.W - 4 - pw
		var from := -pw if not flip else UI.W
		var x := int(lerpf(from, px, slide))
		_draw_maybe_flipped(_portrait, Vector2(x, BAND_Y + 4), flip, pw)
	# 墨點飛濺（帶的上下溢出）
	if not _ink.is_empty():
		var k := clampi(int((t - IN_SEC) * 12.0), 0, _ink.size() - 1)
		_draw_maybe_flipped(_ink[k], Vector2(0, BAND_Y - 22), flip, UI.W)
		_draw_maybe_flipped(_ink[(k + 2) % _ink.size()], Vector2(0, BAND_Y + 22), not flip, UI.W)
	# 招式名（16 px）＋類別朱印
	if t >= IN_SEC + 0.05:
		var name := str(spec.get("name", ""))
		var fs := 16
		var tw := int(_title_font.get_string_size(name, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x)
		var seal_w := 18 if _seal != null else 0
		var total := tw + seal_w
		var nx: int
		if _portrait == null:
			nx = int((UI.W - total) / 2)
		elif not flip:
			nx = UI.W - 6 - total
		else:
			nx = 6
		var ny := BAND_Y + BAND_H - 12
		_outlined_text(Vector2(nx, ny), name, fs)
		if _seal != null:
			draw_texture(_seal, Vector2(nx + tw + 2, ny - 14))
	# 圓滿印：晚 0.15 秒蓋上
	if spec.get("yuanman", false) and _seal_yuanman != null and t >= IN_SEC + 0.2:
		var sx := UI.W - 22 if not flip else 6
		draw_texture(_seal_yuanman, Vector2(sx, BAND_Y + 4))


func _outlined_text(pos: Vector2, s: String, fs: int) -> void:
	var ink := UI.C("ink0")
	for d in [Vector2(-1, 0), Vector2(1, 0), Vector2(0, -1), Vector2(0, 1), Vector2(1, 1)]:
		draw_string(_title_font, pos + d, s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, ink)
	draw_string(_title_font, pos, s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UI.C("paper4"))


## 對手版：在 [pos.x, pos.x + w] 內水平翻轉（以 x 縮放 -1 的繪製變換，像素大小不變）。
func _draw_maybe_flipped(tex: Texture2D, pos: Vector2, flip: bool, w: int) -> void:
	if not flip:
		draw_texture(tex, pos)
	else:
		draw_set_transform(Vector2(pos.x + w, pos.y), 0.0, Vector2(-1, 1))
		draw_texture(tex, Vector2.ZERO)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
