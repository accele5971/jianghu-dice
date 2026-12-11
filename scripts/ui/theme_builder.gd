## 產生 assets/theme/main_theme.tres（唯一的調色盤與元件樣式來源）。
## 重新產生：godot --headless --path . --import && godot --headless --path . -s res://scripts/ui/theme_builder.gd
## 介面腳本只讀取 .tres：顏色用 theme.get_color(<名稱>, "Palette")（見 ui_kit.gd 的 C()）。
##
## 元件外觀來自 assets/ui/（tools/art/ui_*.py 產生）的九宮格 PNG（StyleBoxTexture，邊與中央平鋪、不拉伸）；
## 某張圖缺檔時，該樣式退回 StyleBoxFlat 平塗框（同樣只用主調色盤的顏色）。
extends SceneTree

const OUT_PATH := "res://assets/theme/main_theme.tres"
const FONT_PATH := "res://assets/fonts/Cubic_11.ttf"
const TITLE_FONT_PATH := "res://assets/fonts/Unifont_16_subset.ttf"
const PALETTE_JSON := "res://assets/palette/main48.json"
const UI_DIR := "res://assets/ui/"

## 舊的 8 個語意色名（介面程式沿用）對到 48 色主調色盤。
const ALIASES := {
	"ink": ["ink", 1],         # 墨：文字、描邊
	"night": ["ink", 2],       # 深色面板
	"stone": ["ink", 5],       # 停用、次要文字
	"paper": ["paper", 3],     # 宣紙：底色
	"sand": ["paper", 2],      # 舊紙
	"vermilion": ["vermilion", 2],  # 朱紅：氣血、強調、危險
	"azure": ["azurite", 3],   # 石青：內力、選取
	"gamboge": ["gamboge", 3], # 藤黃：銀兩、高亮
}

const FONT_SIZE := 12   # 正文（Cubic 11 原生 12 px）
const TITLE_SIZE := 16  # 標題（Unifont 原生 16 px）

static var _manifest := {}


func _initialize() -> void:
	var t := build()
	var err := ResourceSaver.save(t, OUT_PATH)
	print("theme saved: ", OUT_PATH, " err=", err, " textures=", _count_textures(t))
	quit(0 if err == OK else 1)


static func _count_textures(t: Theme) -> int:
	var n := 0
	for type in t.get_stylebox_type_list():
		for name in t.get_stylebox_list(type):
			if t.get_stylebox(name, type) is StyleBoxTexture:
				n += 1
	return n


static func palette() -> Dictionary:
	var out := {}
	var d = JSON.parse_string(FileAccess.get_file_as_string(PALETTE_JSON))
	if d is Dictionary:
		for ramp in d["ramps"]:
			var arr: Array = d["ramps"][ramp]
			for i in arr.size():
				out["%s%d" % [ramp, i]] = Color(arr[i])
	for k in ALIASES:
		out[k] = out.get("%s%d" % ALIASES[k], Color.MAGENTA)
	return out


static func manifest() -> Dictionary:
	if _manifest.is_empty():
		var p := UI_DIR + "manifest.json"
		if FileAccess.file_exists(p):
			var d = JSON.parse_string(FileAccess.get_file_as_string(p))
			if d is Dictionary:
				_manifest = d.get("files", {})
	return _manifest


static func box(bg: Color, border: Color, bw := 1, margin_h := 3, margin_v := 1) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(bw)
	s.content_margin_left = margin_h
	s.content_margin_right = margin_h
	s.content_margin_top = margin_v
	s.content_margin_bottom = margin_v
	s.anti_aliasing = false
	return s


## 九宮格貼圖樣式；缺檔時回傳 fallback。
static func tbox(file: String, fallback: StyleBox) -> StyleBox:
	var path := UI_DIR + file
	if not ResourceLoader.exists(path):
		return fallback
	var tex: Texture2D = load(path)
	if tex == null:
		return fallback
	var meta: Dictionary = manifest().get(file, {})
	var m: Array = meta.get("margin", [4, 4, 4, 4])
	var c: Array = meta.get("content", [3, 2, 3, 2])
	var s := StyleBoxTexture.new()
	s.texture = tex
	s.texture_margin_left = m[0]
	s.texture_margin_top = m[1]
	s.texture_margin_right = m[2]
	s.texture_margin_bottom = m[3]
	s.content_margin_left = c[0]
	s.content_margin_top = c[1]
	s.content_margin_right = c[2]
	s.content_margin_bottom = c[3]
	var mode := StyleBoxTexture.AXIS_STRETCH_MODE_TILE if meta.get("tile", true) else StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
	s.axis_stretch_horizontal = mode
	s.axis_stretch_vertical = mode
	return s


static func text_color(file: String, fallback: Color) -> Color:
	var meta: Dictionary = manifest().get(file, {})
	return Color(str(meta["text"])) if meta.has("text") else fallback


## 一組按鈕樣式：prefix_normal / _hover / _pressed / _disabled。
static func button_set(t: Theme, type: String, prefix: String, flat: Array, p: Dictionary) -> void:
	var states := ["normal", "hover", "pressed", "disabled"]
	for i in states.size():
		var st: String = states[i]
		t.set_stylebox(st, type, tbox("%s_%s.png" % [prefix, st], flat[i]))
	t.set_stylebox("hover_pressed", type, t.get_stylebox("pressed", type))
	t.set_stylebox("focus", type, StyleBoxEmpty.new())
	var txt := text_color(prefix + "_normal.png", p["ink"])
	t.set_color("font_color", type, txt)
	t.set_color("font_hover_color", type, text_color(prefix + "_hover.png", txt))
	t.set_color("font_pressed_color", type, text_color(prefix + "_pressed.png", txt))
	t.set_color("font_hover_pressed_color", type, text_color(prefix + "_pressed.png", txt))
	t.set_color("font_focus_color", type, txt)
	t.set_color("font_disabled_color", type, text_color(prefix + "_disabled.png", p["stone"]))


static func build() -> Theme:
	_manifest = {}
	var p := palette()
	var t := Theme.new()
	t.default_font = load(FONT_PATH)
	t.default_font_size = FONT_SIZE
	for k in p:
		t.set_color(k, "Palette", p[k])
	var title_font: Font = load(TITLE_FONT_PATH) if ResourceLoader.exists(TITLE_FONT_PATH) else t.default_font

	# Label
	t.set_color("font_color", "Label", p["ink"])
	t.set_constant("line_spacing", "Label", 1)
	t.set_type_variation("LabelLight", "Label")
	t.set_color("font_color", "LabelLight", p["paper4"])
	t.set_type_variation("LabelMuted", "Label")
	t.set_color("font_color", "LabelMuted", p["ink4"])
	t.set_type_variation("LabelAccent", "Label")
	t.set_color("font_color", "LabelAccent", p["vermilion2"])
	t.set_type_variation("LabelGold", "Label")
	t.set_color("font_color", "LabelGold", p["gamboge1"])
	# 標題 16 px（Unifont，原生點陣大小，不縮放）
	t.set_type_variation("LabelTitle", "Label")
	t.set_font("font", "LabelTitle", title_font)
	t.set_font_size("font_size", "LabelTitle", TITLE_SIZE)
	t.set_color("font_color", "LabelTitle", p["ink0"])
	t.set_type_variation("LabelHeader", "Label")
	t.set_font("font", "LabelHeader", title_font)
	t.set_font_size("font_size", "LabelHeader", TITLE_SIZE)
	t.set_color("font_color", "LabelHeader", p["paper4"])
	t.set_constant("line_spacing", "LabelHeader", 0)

	# Button：宣紙按鈕
	button_set(t, "Button", "btn", [box(p["paper3"], p["ink1"]), box(p["gamboge4"], p["ink1"]),
		box(p["paper2"], p["ink1"]), box(p["paper2"], p["ink5"])], p)
	# 朱印主按鈕
	t.set_type_variation("ButtonMain", "Button")
	button_set(t, "ButtonMain", "btn_main", [box(p["vermilion2"], p["vermilion0"]), box(p["vermilion3"], p["vermilion0"]),
		box(p["vermilion1"], p["vermilion0"]), box(p["paper2"], p["ink5"])], p)
	if not ResourceLoader.exists(UI_DIR + "btn_main_normal.png"):
		t.set_color("font_color", "ButtonMain", p["paper4"])
	# 木牌按鈕（客棧畫面）
	t.set_type_variation("ButtonWood", "Button")
	button_set(t, "ButtonWood", "btn_wood", [box(p["wood3"], p["wood0"]), box(p["wood4"], p["wood0"]),
		box(p["wood2"], p["wood0"]), box(p["wood1"], p["wood0"])], p)
	if not ResourceLoader.exists(UI_DIR + "btn_wood_normal.png"):
		t.set_color("font_color", "ButtonWood", p["paper4"])
	# 卡片（功課、地點、路段）
	t.set_type_variation("ButtonCard", "Button")
	button_set(t, "ButtonCard", "card", [box(p["paper4"], p["ink3"], 1, 4, 3), box(p["gamboge4"], p["ink1"], 1, 4, 3),
		box(p["paper2"], p["ink1"], 1, 4, 3), box(p["paper2"], p["ink5"], 1, 4, 3)], p)
	# 選項：未選中為卡片，滑過／按下為選項高亮框（藤黃底、朱色角括）
	t.set_type_variation("ButtonChoice", "ButtonCard")
	var sel := tbox("choice_sel.png", box(p["gamboge4"], p["vermilion2"], 1, 6, 3))
	t.set_stylebox("hover", "ButtonChoice", sel)
	t.set_stylebox("pressed", "ButtonChoice", sel)
	t.set_stylebox("hover_pressed", "ButtonChoice", sel)
	t.set_stylebox("focus", "ButtonChoice", StyleBoxEmpty.new())
	var normal_card: StyleBox = t.get_stylebox("normal", "ButtonCard").duplicate()
	normal_card.content_margin_left = sel.content_margin_left
	t.set_stylebox("normal", "ButtonChoice", normal_card)

	# Panel
	var paper := tbox("panel_paper.png", box(p["paper3"], p["ink1"], 1, 3, 2))
	t.set_stylebox("panel", "PanelContainer", paper)
	t.set_stylebox("panel", "Panel", paper)
	t.set_type_variation("PanelDark", "PanelContainer")
	t.set_stylebox("panel", "PanelDark", tbox("panel_ink.png", box(p["ink2"], p["ink0"], 1, 3, 2)))
	t.set_type_variation("PanelSand", "PanelContainer")
	t.set_stylebox("panel", "PanelSand", tbox("panel_paper_old.png", box(p["paper2"], p["ink1"], 1, 3, 2)))
	t.set_type_variation("PanelWood", "PanelContainer")
	t.set_stylebox("panel", "PanelWood", tbox("panel_wood.png", box(p["paper3"], p["wood1"], 2, 4, 3)))
	t.set_type_variation("PanelDialogue", "PanelContainer")
	t.set_stylebox("panel", "PanelDialogue", tbox("panel_dialogue.png", box(p["paper4"], p["ink1"], 1, 4, 3)))
	t.set_type_variation("PanelSel", "PanelContainer")
	t.set_stylebox("panel", "PanelSel", sel)
	t.set_type_variation("PanelFlat", "PanelContainer")
	t.set_stylebox("panel", "PanelFlat", box(p["paper3"], p["paper3"], 0, 0, 0))

	# 捲軸：細、無圓角
	for sb in ["VScrollBar", "HScrollBar"]:
		t.set_stylebox("scroll", sb, tbox("scroll_track.png", box(p["paper2"], p["paper2"], 0, 1, 1)))
		var g := tbox("scroll_grabber.png", box(p["ink4"], p["ink4"], 0, 1, 1))
		t.set_stylebox("grabber", sb, g)
		t.set_stylebox("grabber_highlight", sb, g)
		t.set_stylebox("grabber_pressed", sb, g)

	# 分隔線
	var sep := StyleBoxLine.new()
	sep.color = p["ink4"]
	sep.thickness = 1
	t.set_stylebox("separator", "HSeparator", sep)
	t.set_constant("separation", "HSeparator", 3)
	t.set_constant("separation", "VBoxContainer", 2)
	t.set_constant("separation", "HBoxContainer", 2)
	t.set_constant("h_separation", "GridContainer", 2)
	t.set_constant("v_separation", "GridContainer", 2)
	return t
