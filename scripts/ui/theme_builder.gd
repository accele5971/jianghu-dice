## 產生 assets/theme/main_theme.tres（唯一的調色盤與元件樣式來源）。
## 重新產生：godot --headless --path . -s res://scripts/ui/theme_builder.gd
## 介面腳本只讀取 .tres：顏色用 theme.get_color(<名稱>, "Palette")（見 ui_kit.gd 的 C()）。
extends SceneTree

const OUT_PATH := "res://assets/theme/main_theme.tres"
const FONT_PATH := "res://assets/fonts/Cubic_11.ttf"

## 8 色調色盤：水墨灰階與宣紙米色為底，朱紅、石青、藤黃點綴（00_開發計畫 像素美術風格規範）。
const PALETTE := {
	"ink": Color("1e1c24"),      # 墨：文字、描邊
	"night": Color("34364a"),    # 夜：深色面板、夜空
	"stone": Color("6f6a78"),    # 石灰：停用、次要文字
	"paper": Color("eadfc4"),    # 宣紙：底色
	"sand": Color("c9b48a"),     # 沙：按鈕、面板
	"vermilion": Color("b23a2b"), # 朱紅：氣血、強調、危險
	"azure": Color("3d6e80"),    # 石青：內力、選取
	"gamboge": Color("e0a83a"),  # 藤黃：銀兩、高亮
}

const FONT_SIZE := 12
const TITLE_SIZE := 24


func _initialize() -> void:
	var t := build()
	var err := ResourceSaver.save(t, OUT_PATH)
	print("theme saved: ", OUT_PATH, " err=", err)
	quit(0 if err == OK else 1)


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


static func build() -> Theme:
	var p := PALETTE
	var t := Theme.new()
	t.default_font = load(FONT_PATH)
	t.default_font_size = FONT_SIZE
	for k in p:
		t.set_color(k, "Palette", p[k])

	# Label
	t.set_color("font_color", "Label", p["ink"])
	t.set_constant("line_spacing", "Label", 1)
	t.set_type_variation("LabelLight", "Label")
	t.set_color("font_color", "LabelLight", p["paper"])
	t.set_type_variation("LabelMuted", "Label")
	t.set_color("font_color", "LabelMuted", p["stone"])
	t.set_type_variation("LabelAccent", "Label")
	t.set_color("font_color", "LabelAccent", p["vermilion"])
	t.set_type_variation("LabelTitle", "Label")
	t.set_font_size("font_size", "LabelTitle", TITLE_SIZE)
	t.set_color("font_color", "LabelTitle", p["ink"])

	# Button
	t.set_stylebox("normal", "Button", box(p["sand"], p["ink"]))
	t.set_stylebox("hover", "Button", box(p["gamboge"], p["ink"]))
	t.set_stylebox("pressed", "Button", box(p["azure"], p["ink"]))
	t.set_stylebox("hover_pressed", "Button", box(p["azure"], p["ink"]))
	t.set_stylebox("disabled", "Button", box(p["paper"], p["stone"]))
	t.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	t.set_color("font_color", "Button", p["ink"])
	t.set_color("font_hover_color", "Button", p["ink"])
	t.set_color("font_pressed_color", "Button", p["paper"])
	t.set_color("font_hover_pressed_color", "Button", p["paper"])
	t.set_color("font_focus_color", "Button", p["ink"])
	t.set_color("font_disabled_color", "Button", p["stone"])
	# 卡片式按鈕（地圖路段、選項）
	t.set_type_variation("ButtonCard", "Button")
	t.set_stylebox("normal", "ButtonCard", box(p["paper"], p["ink"], 1, 4, 3))
	t.set_stylebox("hover", "ButtonCard", box(p["gamboge"], p["ink"], 1, 4, 3))
	t.set_stylebox("pressed", "ButtonCard", box(p["azure"], p["ink"], 1, 4, 3))
	t.set_stylebox("disabled", "ButtonCard", box(p["sand"], p["stone"], 1, 4, 3))
	# 朱紅主按鈕
	t.set_type_variation("ButtonMain", "Button")
	t.set_stylebox("normal", "ButtonMain", box(p["vermilion"], p["ink"]))
	t.set_stylebox("hover", "ButtonMain", box(p["gamboge"], p["ink"]))
	t.set_color("font_color", "ButtonMain", p["paper"])
	t.set_color("font_hover_color", "ButtonMain", p["ink"])

	# Panel
	t.set_stylebox("panel", "PanelContainer", box(p["paper"], p["ink"], 1, 3, 2))
	t.set_stylebox("panel", "Panel", box(p["paper"], p["ink"]))
	t.set_type_variation("PanelDark", "PanelContainer")
	t.set_stylebox("panel", "PanelDark", box(p["night"], p["ink"], 1, 3, 2))
	t.set_type_variation("PanelSand", "PanelContainer")
	t.set_stylebox("panel", "PanelSand", box(p["sand"], p["ink"], 1, 3, 2))
	t.set_type_variation("PanelFlat", "PanelContainer")
	t.set_stylebox("panel", "PanelFlat", box(p["paper"], p["paper"], 0, 0, 0))

	# 捲軸：細、無圓角
	for sb in ["VScrollBar", "HScrollBar"]:
		t.set_stylebox("scroll", sb, box(p["sand"], p["sand"], 0, 1, 1))
		t.set_stylebox("grabber", sb, box(p["stone"], p["stone"], 0, 1, 1))
		t.set_stylebox("grabber_highlight", sb, box(p["ink"], p["ink"], 0, 1, 1))
		t.set_stylebox("grabber_pressed", sb, box(p["ink"], p["ink"], 0, 1, 1))

	# 分隔線
	var sep := StyleBoxLine.new()
	sep.color = p["stone"]
	sep.thickness = 1
	t.set_stylebox("separator", "HSeparator", sep)
	t.set_constant("separation", "HSeparator", 3)
	t.set_constant("separation", "VBoxContainer", 2)
	t.set_constant("separation", "HBoxContainer", 2)
	t.set_constant("h_separation", "GridContainer", 2)
	t.set_constant("v_separation", "GridContainer", 2)
	return t
