## 客棧外觀（暫代像素圖）：依季節換天色、依規模換屋寬與客房窗數、設施與住店客人以小圖示表示。
## 全部以調色盤 8 色的平塗矩形繪製，之後由正式的像素圖替換。
extends Control

const UI = preload("res://scripts/ui/ui_kit.gd")

const FACILITY_GLYPH := {"kitchen": "廚", "cellar": "酒", "stable": "馬", "training_ground": "武",
	"storyteller_stage": "台", "pharmacy": "藥", "study_room": "書", "secret_cellar": "窖"}
const GUEST_COLOR := {"merchant": "gamboge", "escort": "vermilion", "wanderer": "stone", "scholar": "azure",
	"officer": "ink", "alliance_disciple": "paper", "evil_guest": "night"}

var season := "winter"
var level := 1
var rooms := 2
var facilities: Array = []
var guests: Array = []
var damage := 0
var t := 0.0


func setup(session) -> void:
	var st = session.state
	season = str(st.get_value("time.season"))
	level = int(st.get_value("inn.level"))
	rooms = int(session.inn.current_level_info(st).get("rooms", 2))
	facilities = Array(st.inn["facilities"]).duplicate()
	guests = Array(st.inn["guests"]).duplicate()
	damage = int(st.get_value("inn.damage"))
	queue_redraw()


func _process(delta: float) -> void:
	t += delta
	if int(t * 4.0) != int((t - delta) * 4.0):
		queue_redraw()


func _draw() -> void:
	var w := int(size.x)
	var h := int(size.y)
	var ground_y := h - 22
	var sky: String = {"winter": "night", "spring": "azure", "summer": "gamboge", "autumn": "sand"}[season]
	draw_rect(Rect2(0, 0, w, ground_y), UI.C(sky))
	# 遠山
	var hill := UI.C("stone") if season != "winter" else UI.C("ink")
	draw_colored_polygon(PackedVector2Array([Vector2(0, ground_y), Vector2(30, ground_y - 34), Vector2(62, ground_y - 12),
		Vector2(96, ground_y - 40), Vector2(140, ground_y - 14), Vector2(180, ground_y - 30), Vector2(w, ground_y)]), hill)
	if season == "winter":
		draw_rect(Rect2(150, 8, 8, 8), UI.C("paper"))  # 月
	else:
		draw_rect(Rect2(148, 8, 10, 10), UI.C("paper") if season != "summer" else UI.C("vermilion"))
	# 地面
	var ground := UI.C("paper") if season == "winter" else UI.C("sand")
	draw_rect(Rect2(0, ground_y, w, h - ground_y), ground)
	draw_line(Vector2(0, ground_y), Vector2(w, ground_y), UI.C("ink"))

	# 客棧本體：寬度隨規模
	var bw := 64 + level * 14
	var bx := 6
	var wall_h := 30 + (10 if level >= 3 else 0)
	var by := ground_y - wall_h
	draw_rect(Rect2(bx, by, bw, wall_h), UI.C("paper"))
	draw_rect(Rect2(bx, by, bw, wall_h), UI.C("ink"), false)
	# 屋頂
	draw_colored_polygon(PackedVector2Array([Vector2(bx - 6, by + 1), Vector2(bx + 6, by - 12), Vector2(bx + bw - 6, by - 12),
		Vector2(bx + bw + 6, by + 1)]), UI.C("ink"))
	draw_line(Vector2(bx - 6, by + 1), Vector2(bx + bw + 6, by + 1), UI.C("vermilion"), 1)
	# 招牌
	var sign := Rect2(bx + bw / 2 - 26, by - 10, 52, 13)
	draw_rect(sign, UI.C("night"))
	var font := get_theme_default_font()
	draw_string(font, Vector2(sign.position.x + 2, sign.position.y + 11), "歸雁客棧", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, UI.C("gamboge"))
	# 客房窗：一間一扇
	var cols := maxi(1, rooms / (2 if level >= 3 else 1))
	var rows := 2 if level >= 3 else 1
	var shown := 0
	for r in rows:
		for c in cols:
			if shown >= rooms:
				break
			var wx := bx + 6 + c * ((bw - 26) / maxi(1, cols))
			var wy := by + 5 + r * 12
			var lit := (season == "winter") or ((int(t) + c + r) % 3 != 0)
			draw_rect(Rect2(wx, wy, 6, 6), UI.C("gamboge") if lit else UI.C("night"))
			draw_rect(Rect2(wx, wy, 6, 6), UI.C("ink"), false)
			shown += 1
	# 門
	draw_rect(Rect2(bx + bw - 16, ground_y - 14, 10, 14), UI.C("night"))
	# 燈籠（閃爍）
	var flick := 1 if int(t * 2.0) % 2 == 0 else 0
	for lx in [bx + 2, bx + bw - 4]:
		draw_line(Vector2(lx, by + 1), Vector2(lx, by + 4), UI.C("ink"))
		draw_rect(Rect2(lx - 2, by + 4, 5, 6 + flick), UI.C("vermilion"))
	# 受損
	for i in damage:
		draw_line(Vector2(bx + 10 + i * 18, by + 2), Vector2(bx + 18 + i * 18, ground_y - 4), UI.C("ink"), 1)

	# 設施小屋
	var fx := bx + bw + 10
	for f in facilities:
		if fx > w - 14:
			break
		draw_rect(Rect2(fx, ground_y - 14, 13, 14), UI.C("sand"))
		draw_rect(Rect2(fx, ground_y - 14, 13, 14), UI.C("ink"), false)
		draw_string(font, Vector2(fx + 1, ground_y - 2), FACILITY_GLYPH.get(f, "?"), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, UI.C("ink"))
		if f == "kitchen":
			var sy := ground_y - 18 - (int(t * 3.0) % 3)
			draw_rect(Rect2(fx + 9, sy, 2, 2), UI.C("stone"))
		fx += 16

	# 住店客人
	var gx := 10
	for gid in guests:
		var col := UI.C(GUEST_COLOR.get(gid, "stone"))
		var bob := 1 if (int(t * 2.0) + gx) % 2 == 0 else 0
		draw_rect(Rect2(gx, ground_y + 5 - bob, 4, 4), UI.C("paper") if gid != "alliance_disciple" else UI.C("sand"))
		draw_rect(Rect2(gx - 1, ground_y + 9 - bob, 6, 8), col)
		draw_rect(Rect2(gx - 1, ground_y + 5 - bob, 6, 9), UI.C("ink"), false)
		gx += 14

	# 飄雪／風沙
	for i in 14:
		var px := int(fmod(i * 37.0 + t * (8.0 if season == "winter" else 20.0), float(w)))
		var py := int(fmod(i * 23.0 + t * (10.0 if season == "winter" else 3.0), float(ground_y)))
		var pc := UI.C("paper") if season == "winter" else UI.C("sand")
		if season == "winter" or season == "autumn":
			draw_rect(Rect2(px, py, 1, 1), pc)
	draw_rect(Rect2(0, 0, w, h), UI.C("ink"), false)
