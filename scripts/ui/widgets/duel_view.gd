## 過招場景（176×100，背景 180×100 左右各裁 2 px，不縮放）：
##   背景 assets/bg/duel_<terrain>.png；角色 assets/sprites/<id>.png（32×32 sprite sheet，玩家面右、對手面左，
##   腳底站在地面線上；頭上有名字與小氣血條）。
##   待機：行走列的兩個站姿影格輪替；出招：攻擊列 4 格（往前踏）；受擊：受擊格＋白閃；
##   命中時小幅震動；克制成功：畫面一閃＋「剋」字朱印、劍光殘影；決勝／點到為止：定格＋劍光殘影。
## 缺檔：背景退回沙地平塗，角色退回程式繪製的小人（同樣站在地面線上）。
extends Control

const UI = preload("res://scripts/ui/ui_kit.gd")
const Art = preload("res://scripts/ui/art.gd")
const StatBar = preload("res://scripts/ui/widgets/stat_bar.gd")
const BgFx = preload("res://scripts/ui/widgets/bg_fx.gd")

signal round_presented

const VIEW_W := 176
const VIEW_H := 100
const GROUND_Y := 88          # 腳底所在列（背景沒有 manifest 時的預設）
const PLAYER_X := 44          # 腳底中心
const ENEMY_X := 132
const TRAIL_NAMES := ["sword_light", "swordlight", "sword_trail", "slash"]

var terrain := "desert"
var enemy_boss := false
var player_name := ""
var enemy_name := ""
var player_hp := 1.0
var enemy_hp := 1.0
var t := 0.0
var bg: Texture2D
var bg_rect: TextureRect
var fx
var ground_y := GROUND_Y
var sheets := {"a": null, "b": null}
var sprite_ids := {"a": "", "b": ""}
# 演出狀態
var anim := {"a": "idle", "b": "idle"}   # idle / attack / hurt / down
var anim_t := {"a": 0.0, "b": 0.0}
var lunge := {"a": 0, "b": 0}
var flash := {"a": false, "b": false}
var shake := Vector2i.ZERO
var screen_flash := false
var ke_seal_side := ""
var trail_side := ""
var trail_t := -1.0
var frozen := false
var _trail_frames: Array = []
var _presenting := false
# 舊版相容（duel.gd 以前呼叫 flash()）
var flash_a := ""
var flash_b := ""


## lut：assets/bg/manifest.json 的色調表名（例如 "winter_day"），讓單一張過招背景有季節感；"" = 不套。
func setup(terrain_: String, a: Dictionary, b: Dictionary, player_sprite: String, enemy_sprite: String, lut := "") -> void:
	terrain = terrain_
	enemy_boss = bool(b.get("boss", false))
	player_name = str(a.get("name", ""))
	enemy_name = str(b.get("name", ""))
	player_hp = float(a.get("hp", 1)) / maxf(1.0, float(a.get("max_hp", 1)))
	enemy_hp = float(b.get("hp", 1)) / maxf(1.0, float(b.get("max_hp", 1)))
	bg = Art.tex("bg/duel_%s.png" % terrain)
	if bg_rect != null:
		bg_rect.queue_free()
		bg_rect = null
	if bg != null:
		bg_rect = UI.image(bg)
		bg_rect.show_behind_parent = true  # 背景在角色之下
		bg_rect.position = Vector2(-2, 0)
		if lut != "":
			bg_rect.material = BgFx.lut_material(lut)
		add_child(bg_rect)
		fx = BgFx.new("duel_%s.png" % terrain)
		var sl = fx.anchor("stand_line_y")
		if sl != null:
			ground_y = int(sl)
	sprite_ids = {"a": player_sprite, "b": enemy_sprite}
	sheets = {"a": Art.sheet(player_sprite), "b": Art.sheet(enemy_sprite)}
	for n in TRAIL_NAMES:
		_trail_frames = Art.frames("fx/" + n)
		if not _trail_frames.is_empty():
			break
	custom_minimum_size = Vector2(VIEW_W, VIEW_H)
	clip_contents = true
	queue_redraw()


func has_bg_art() -> bool:
	return bg != null


func has_sprite(side: String) -> bool:
	return sheets.get(side) != null


func _process(delta: float) -> void:
	if not frozen:
		t += delta
		for s in ["a", "b"]:
			anim_t[s] += delta
	queue_redraw()


# --------------------------------------------------------------------------- #
# 演出
# --------------------------------------------------------------------------- #

## 播放一回合：先手方出招 → 對手受擊（震動）→ 後手方出招 → 受擊；最後是短演出（剋、決勝）。
## summary：Combat.resolve_round 的回傳；shorts：CutinRules.decide 的 short。結束時發 round_presented。
func present(summary: Dictionary, shorts: Array) -> void:
	_presenting = true
	var first := str(summary.get("first", "a"))
	var dmg: Dictionary = summary.get("damage", {})
	var counter_side := ""
	var finish: Dictionary = {}
	for e in shorts:
		if e.get("type") == "counter":
			counter_side = str(e.get("side", ""))
		elif e.get("type") == "finish":
			finish = e
	var acted: Dictionary = summary.get("actions", {})
	for s in [first, "b" if first == "a" else "a"]:
		if not is_inside_tree():
			return
		var o := "b" if s == "a" else "a"
		if acted.get(s, {}).get("guard", false) or not acted.get(s, {}).has("move"):
			continue
		await _strike(s)
		if int(dmg.get(s, 0)) > 0:
			if s == counter_side:
				await _counter_fx(s)
			await _hurt(o)
	if not finish.is_empty() and is_inside_tree():
		await _finish_fx(str(finish.get("side", "a")), str(finish.get("outcome", "")))
	_presenting = false
	round_presented.emit()


func _wait(sec: float) -> void:
	if is_inside_tree():
		await get_tree().create_timer(sec).timeout


func _strike(s: String) -> void:
	anim[s] = "attack"
	anim_t[s] = 0.0
	var fps: float = sheets[s].fps_attack if sheets[s] != null else 10.0
	for i in 4:
		lunge[s] = [2, 6, 4, 1][i]
		await _wait(1.0 / fps)
	lunge[s] = 0
	anim[s] = "idle"


func _hurt(o: String) -> void:
	anim[o] = "hurt"
	anim_t[o] = 0.0
	for i in 6:
		flash[o] = i % 2 == 0
		shake = Vector2i([2, -2, 1, -1, 1, 0][i], [1, 0, -1, 1, 0, 0][i])
		await _wait(0.04)
	flash[o] = false
	shake = Vector2i.ZERO
	await _wait(0.08)
	anim[o] = "idle"


## 克制成功：一閃＋「剋」字朱印＋劍光，約 0.4 秒。
func _counter_fx(s: String) -> void:
	screen_flash = true
	ke_seal_side = s
	trail_side = s
	trail_t = 0.0
	await _wait(0.06)
	screen_flash = false
	await _wait(0.04)
	screen_flash = true
	await _wait(0.04)
	screen_flash = false
	await _wait(0.26)
	ke_seal_side = ""


## 決勝一擊／點到為止：定格＋劍光殘影，約 0.5 秒。
func _finish_fx(winner: String, outcome: String) -> void:
	trail_side = winner if winner in ["a", "b"] else "a"
	trail_t = 0.0
	frozen = true
	await _wait(0.5)
	frozen = false
	var loser := "b" if winner == "a" else "a"
	if outcome == "ko":
		anim[loser] = "down"


## 舊介面：出招時閃一下該招類別的顏色（沒有 sprite 時的暫代演出）。
func flash_classes(cls_a: String, cls_b: String) -> void:
	flash_a = cls_a
	flash_b = cls_b


# --------------------------------------------------------------------------- #
# 繪製
# --------------------------------------------------------------------------- #

func _draw() -> void:
	var o := Vector2(shake)
	if bg_rect != null:
		bg_rect.position = Vector2(-2, 0) + o
		if fx != null:
			fx.draw(self, t, Vector2(180, VIEW_H), Vector2(-2, 0) + o)
	else:
		draw_rect(Rect2(0, 0, VIEW_W, VIEW_H), UI.C("paper2"))
		draw_rect(Rect2(0, ground_y + 1, VIEW_W, VIEW_H - ground_y - 1), UI.C("paper3"))
		draw_line(Vector2(0, ground_y + 1), Vector2(VIEW_W, ground_y + 1), UI.C("paper1"))
		for i in 6:
			draw_rect(Rect2(i * 34 + int(fmod(t * 6.0, 34.0)), ground_y + 6, 6, 1), UI.C("paper1"))
	# 劍光殘影（在角色之下）
	if trail_t >= 0.0:
		_draw_trail(o)
	_draw_fighter("a", PLAYER_X, o)
	_draw_fighter("b", ENEMY_X, o)
	_draw_heads(o)
	if ke_seal_side != "":
		var seal := Art.ui("seal_ke.png")
		var x := (PLAYER_X if ke_seal_side == "a" else ENEMY_X) - 8
		if seal != null:
			draw_texture(seal, Vector2(x, 6) + o)
		else:
			draw_string(get_theme_default_font(), Vector2(x, 18) + o, "剋", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, UI.C("vermilion2"))
	if screen_flash:
		# 宣紙色隔行閃光（以調色盤色覆蓋一半像素）
		for y in range(0, VIEW_H, 2):
			draw_rect(Rect2(0, y, VIEW_W, 1), UI.C("paper4"))
	draw_rect(Rect2(0, 0, VIEW_W, VIEW_H), UI.C("ink0"), false)


func _sprite_tex(s: String) -> Texture2D:
	var sh = sheets[s]
	if sh == null:
		return null
	var dir := "right" if s == "a" else "left"
	match anim[s]:
		"attack":
			return sh.attack(dir, clampi(int(anim_t[s] * sh.fps_attack), 0, 3))
		"hurt":
			return sh.hurt(dir)
		"down":
			return sh.down()
	# 待機：兩個站姿影格輪替（每 0.5 秒）
	return sh.walk(dir, 0 if int(t * 2.0) % 2 == 0 else 2)


func _draw_fighter(s: String, foot_x: int, o: Vector2) -> void:
	var sh = sheets[s]
	var dx: int = lunge[s] if s == "a" else -lunge[s]
	if sh != null:
		var tex := _sprite_tex(s)
		var pos := Vector2(foot_x + dx - int(sh.anchor.x), ground_y - int(sh.anchor.y)) + o
		if flash[s]:
			# 白閃：以單色剪影覆蓋（調色盤色）
			_draw_silhouette(tex, pos, UI.C("paper4"))
		else:
			draw_texture(tex, pos)
		return
	# 暫代小人（2 倍格的平塗人形，站在地面線上）
	var body := UI.C("azure") if s == "a" else (UI.C("night") if not enemy_boss else UI.C("vermilion"))
	var accent := UI.C("paper") if s == "a" else (UI.C("vermilion") if not enemy_boss else UI.C("ink"))
	var bob := (1 if int(t * 2.0) % 2 == 0 else 0) if anim[s] == "idle" else 0
	var x := foot_x + dx - 7
	var y := ground_y - 21
	if flash[s]:
		body = UI.C("paper4")
	_figure(Vector2(x, y) + o, body, 2, s == "b", bob, accent)


func _draw_silhouette(tex: Texture2D, pos: Vector2, c: Color) -> void:
	# 剪影：不透明像素整個換成單一調色盤色（modulate 混色會產生色盤外顏色，所以逐像素做一次並快取）。
	var key := str(tex.get_instance_id())
	if not _sil_cache.has(key):
		var img: Image
		if tex is AtlasTexture:
			var at := tex as AtlasTexture
			var full := at.atlas.get_image()
			img = full.get_region(Rect2i(at.region)) if full != null else null
		else:
			img = tex.get_image()
		if img == null:
			draw_texture(tex, pos)
			return
		if img.is_compressed():
			img.decompress()
		var out := Image.create(img.get_width(), img.get_height(), false, Image.FORMAT_RGBA8)
		for yy in img.get_height():
			for xx in img.get_width():
				if img.get_pixel(xx, yy).a > 0.5:
					out.set_pixel(xx, yy, c)
		_sil_cache[key] = ImageTexture.create_from_image(out)
	draw_texture(_sil_cache[key], pos)


var _sil_cache := {}


func _figure(p: Vector2, body: Color, s: int, facing_left: bool, bob: int, accent: Color) -> void:
	var x := int(p.x)
	var y := int(p.y)
	draw_rect(Rect2(x + 2 * s, y + bob, 3 * s, 3 * s), UI.C("skin3"))
	draw_rect(Rect2(x + 2 * s, y + bob, 3 * s, 1 * s), UI.C("ink"))
	draw_rect(Rect2(x + 1 * s, y + 3 * s + bob, 5 * s, 5 * s), body)
	draw_rect(Rect2(x + 1 * s, y + 6 * s + bob, 5 * s, 1 * s), accent)
	draw_rect(Rect2(x + 1 * s, y + 8 * s, 2 * s, 3 * s - 1), UI.C("ink"))
	draw_rect(Rect2(x + 4 * s, y + 8 * s, 2 * s, 3 * s - 1), UI.C("ink"))
	var hx := x - 3 * s if facing_left else x + 6 * s
	draw_rect(Rect2(hx, y + 4 * s + bob, 3 * s, 1 * s), UI.C("ink6"))


## 頭上：名字（12 px）與小氣血條。
func _draw_heads(o: Vector2) -> void:
	var font := get_theme_default_font()
	var ink := UI.C("ink0")
	for s in ["a", "b"]:
		var fx: int = PLAYER_X if s == "a" else ENEMY_X
		var top := ground_y - 32 - 1
		var nm: String = player_name if s == "a" else enemy_name
		var w := int(font.get_string_size(nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x)
		var nx := clampi(fx - w / 2, 2, VIEW_W - 2 - w)
		var ny := top - 9
		# 名字：墨色描邊的宣紙字，任何背景都看得清
		for d in [Vector2(-1, 0), Vector2(1, 0), Vector2(0, -1), Vector2(0, 1)]:
			draw_string(font, Vector2(nx, ny) + d + o, nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, ink)
		draw_string(font, Vector2(nx, ny) + o, nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 12,
			UI.C("paper4") if s == "a" else (UI.C("vermilion4") if enemy_boss else UI.C("paper4")))
		var ratio := player_hp if s == "a" else enemy_hp
		StatBar.draw_bar(self, Rect2i(fx - 14 + int(o.x), top - 6 + int(o.y), 28, 5), ratio, "red", UI.C("vermilion"), ink, UI.C("paper4"))


func _draw_trail(o: Vector2) -> void:
	var age := trail_t
	if not frozen:
		trail_t += get_process_delta_time()
	if age > 0.5:
		trail_t = -1.0
		trail_side = ""
		return
	var from_x := PLAYER_X if trail_side == "a" else ENEMY_X
	var to_x := ENEMY_X if trail_side == "a" else PLAYER_X
	if not _trail_frames.is_empty():
		# fx/slash：疊在出招者前方，朝右；對手朝左時水平翻轉（assets/fx/manifest.json）
		var tex: Texture2D = _trail_frames[clampi(int(age * 12.0), 0, _trail_frames.size() - 1)]
		var cy := ground_y - 14 - tex.get_height() / 2
		if trail_side == "a":
			draw_texture(tex, Vector2(from_x + 6, cy) + o)
		else:
			var cx := from_x - 6 - tex.get_width()
			draw_set_transform(Vector2(cx + tex.get_width(), cy) + o, 0.0, Vector2(-1, 1))
			draw_texture(tex, Vector2.ZERO)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		return
	# 程式繪製的劍光：一道由出招者劃向對手的弧，殘影隨時間由亮轉淡（調色盤色階）
	var cols := [UI.C("paper4"), UI.C("azurite5"), UI.C("azurite4"), UI.C("ink6")]
	var stage := clampi(int(age / 0.5 * 4.0), 0, 3)
	var n := 28
	for i in n:
		var u := float(i) / float(n - 1)
		var x := int(lerpf(from_x + (8 if trail_side == "a" else -8), to_x, u))
		var y := int(ground_y - 18 - sin(u * PI) * 14.0)
		var c: Color = cols[mini(3, stage + int((1.0 - u) * 2.0))]
		draw_rect(Rect2(Vector2(x, y) + o, Vector2(2, 1)), c)
		if i % 3 == 0 and stage < 2:
			draw_rect(Rect2(Vector2(x, y + 1) + o, Vector2(1, 1)), UI.C("azurite5"))
