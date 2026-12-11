## 客棧外景（180×140）：主畫面與標題畫面（缺 title.png 時）共用。
##   背景 assets/bg/inn_exterior_<season>_<day|night>.png（缺檔退回 inn_view.gd 程式繪製的暫代圖）
##   動態圖層依 assets/bg/manifest.json 的 fx（冬季雪、秋季落葉、夜裡燈籠）；見 bg_fx.gd
##   夜景另以「調色盤循環」讓窗光在相鄰色階間跳動（只把調色盤色換成調色盤色，不產生新顏色）
##   徒弟小人 assets/sprites/disciple_m.png 在門前（anchors.guest_area）踱步（缺檔則略過）
## 晝夜：見 docs/dev/ui.md「晝夜」。
extends Control

const UI = preload("res://scripts/ui/ui_kit.gd")
const Art = preload("res://scripts/ui/art.gd")
const InnView = preload("res://scripts/ui/widgets/inn_view.gd")
const BgFx = preload("res://scripts/ui/widgets/bg_fx.gd")

const W := 180
const H := 140
## 調色盤循環：窗光（藤黃 3／4）在相鄰色階間跳動。
const CYCLE_SHADER := """
shader_type canvas_item;
uniform vec4 src[2];
uniform vec4 dst[2];
void fragment() {
	vec4 c = texture(TEXTURE, UV);
	for (int i = 0; i < 2; i++) {
		if (distance(c.rgb, src[i].rgb) < 0.004) { c.rgb = dst[i].rgb; break; }
	}
	COLOR = c;
}
"""

var season := "winter"
var night := false
var bg_rect: TextureRect
var placeholder: Control
var walker := false
var fx
var t := 0.0
var _sheet = null
var _walk_x := 96.0
var _walk_dir := -1
var _walk_min := 60.0
var _walk_max := 120.0
var _feet_y := 124
var _mat: ShaderMaterial
var _cycle_t := 0.0


func setup(session, night_ := false) -> void:
	night = night_
	season = str(session.state.get_value("time.season")) if session != null and session.state != null else "winter"
	custom_minimum_size = Vector2(W, H)
	size = Vector2(W, H)
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for c in get_children():
		c.queue_free()
	var file := bg_name(season, night) + ".png"
	var tex := Art.tex("bg/" + file)
	if tex != null:
		bg_rect = UI.image(tex)
		bg_rect.show_behind_parent = true  # 背景畫在本節點 _draw（動態圖層、小人）之下
		add_child(bg_rect)
		if night:
			_mat = ShaderMaterial.new()
			var sh := Shader.new()
			sh.code = CYCLE_SHADER
			_mat.shader = sh
			bg_rect.material = _mat
			_cycle(0)
		fx = BgFx.new(file, season)
		var ga = fx.anchor("guest_area")
		if ga is Array and ga.size() >= 4:
			_walk_min = float(ga[0]) + 8
			_walk_max = float(ga[0]) + float(ga[2]) - 8
			_feet_y = int(ga[1]) + int(ga[3]) / 2
			_walk_x = (_walk_min + _walk_max) / 2
		_sheet = Art.sheet(Art.DISCIPLE_SPRITE)
		walker = _sheet != null
	else:
		placeholder = InnView.new()
		placeholder.size = Vector2(W, H)
		placeholder.custom_minimum_size = Vector2(W, H)
		add_child(placeholder)
		if session != null:
			placeholder.setup(session)
		placeholder.season = season
	set_process(true)


static func bg_name(s: String, is_night: bool) -> String:
	return "inn_exterior_%s_%s" % [s, "night" if is_night else "day"]


func has_art() -> bool:
	return bg_rect != null


func _cycle(phase: int) -> void:
	if _mat == null:
		return
	var a := UI.C("gamboge3")
	var b := UI.C("gamboge4")
	var dst := [a, b]
	match phase % 3:
		1:
			dst = [b, b]
		2:
			dst = [a, a]
	_mat.set_shader_parameter("src", [a, b])
	_mat.set_shader_parameter("dst", dst)


func _process(delta: float) -> void:
	t += delta
	if _mat != null:
		_cycle_t += delta
		if _cycle_t > 0.3:
			_cycle_t = 0.0
			# 大多數時候維持原色，偶爾跳一格（燈火搖曳）
			_cycle(0 if int(t * 10.0) % 4 != 0 else 1 + int(t * 3.0) % 2)
	if walker:
		var pause := fmod(t, 7.0) > 5.5
		if not pause:
			_walk_x += _walk_dir * 10.0 * delta
			if _walk_x < _walk_min:
				_walk_dir = 1
			elif _walk_x > _walk_max:
				_walk_dir = -1
	if bg_rect != null:
		queue_redraw()


func _draw() -> void:
	if bg_rect == null:
		return
	# 小人在動態圖層（雪、落葉）之下、燈籠之上都可以：先畫小人，再疊動態圖層
	if walker and _sheet != null:
		var pause := fmod(t, 7.0) > 5.5
		var tex: Texture2D
		if pause:
			tex = _sheet.idle(int(t * 3.0))
		else:
			tex = _sheet.walk("left" if _walk_dir < 0 else "right", int(t * _sheet.fps_walk))
		draw_texture(tex, Vector2(int(_walk_x) - int(_sheet.anchor.x), _feet_y - int(_sheet.anchor.y)))
	if fx != null:
		fx.draw(self, t, Vector2(W, H))
