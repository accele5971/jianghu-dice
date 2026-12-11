## 背景的動態圖層與色調表，依 assets/bg/manifest.json 與 assets/fx/manifest.json（見 docs/dev/art_bg.md）：
##   files[<bg>].fx = ["snow_far", "lantern@lanterns", "lantern@[[46,22],[126,22]]", …]
##     可平鋪圖層（tileable）：依 scroll（px/秒）持續捲動、依 fps 輪播；
##     小圖層（name@錨點）：左上角對齊 anchors[錨點]（單點或點陣列）＋ anchor_offset。
##   files[<bg>].anchors：ground_y、stand_line_y、guest_area…（Bg.anchor() 讀取）
##   luts[<名>]：色名對色名的置換表；lut_material() 產生調色盤置換 shader（只把調色盤色換成調色盤色）。
## 沒有 manifest 時（其他美術尚未交件、或缺條目）退回：冬季飄雪、秋季落葉的整張疊圖（若有圖），不放小圖層。
extends RefCounted

const Art = preload("res://scripts/ui/art.gd")

const RAMP_PREFIX := {"k": "ink", "p": "paper", "v": "vermilion", "a": "azurite", "g": "gamboge", "w": "wood",
	"b": "bamboo", "s": "skin", "d": "dusk"}
const SWAP_SHADER := """
shader_type canvas_item;
uniform int count = 0;
uniform vec4 src[48];
uniform vec4 dst[48];
void fragment() {
	vec4 c = texture(TEXTURE, UV);
	for (int i = 0; i < count; i++) {
		if (distance(c.rgb, src[i].rgb) < 0.004) { c.rgb = dst[i].rgb; break; }
	}
	COLOR = c;
}
"""

var bg_file := ""
var entry: Dictionary = {}
var layers: Array = []   # {frames, fps, tileable, scroll, positions}


func _init(bg_file_: String, season_fallback := "") -> void:
	bg_file = bg_file_
	var files = Art.manifest("bg").get("files", {})
	entry = files.get(bg_file, {}) if files is Dictionary else {}
	var anims: Dictionary = Art.manifest("fx").get("anims", {})
	var specs: Array = entry.get("fx", [])
	if entry.is_empty() and season_fallback != "":
		specs = {"winter": ["snow_far", "snow_near", "snow"], "autumn": ["leaves"]}.get(season_fallback, [])
	for spec in specs:
		_add(str(spec), anims)


func anchor(key: String, fallback = null):
	return entry.get("anchors", {}).get(key, fallback)


func _add(spec: String, anims: Dictionary) -> void:
	var name := spec
	var where := ""
	if "@" in spec:
		name = spec.get_slice("@", 0)
		where = spec.substr(spec.find("@") + 1)
	var frames: Array = Art.frames("fx/" + name)
	if frames.is_empty():
		return
	var a: Dictionary = anims.get(name, {})
	var full: bool = frames[0].get_width() >= 180
	var layer := {
		"frames": frames, "fps": float(a.get("fps", 6)),
		"tileable": bool(a.get("tileable", full)),
		"scroll": Vector2(float(a.get("scroll", [0, 0])[0]), float(a.get("scroll", [0, 0])[1])) if a.get("scroll") is Array else Vector2.ZERO,
		"positions": [],
	}
	if where != "":
		var off := Vector2.ZERO
		if a.get("anchor_offset") is Array:
			off = Vector2(a["anchor_offset"][0], a["anchor_offset"][1])
		var pts = JSON.parse_string(where) if where.begins_with("[") else anchor(where)
		if pts is Array and not pts.is_empty():
			if not (pts[0] is Array):
				pts = [pts]
			for p in pts:
				if p is Array and p.size() >= 2:
					layer["positions"].append(Vector2(int(p[0]), int(p[1])) + off)
		if layer["positions"].is_empty():
			return  # 小圖但不知道放哪：不亂放
		layer["tileable"] = false
	elif not full:
		return
	layers.append(layer)


func is_empty() -> bool:
	return layers.is_empty()


## 畫所有圖層；area = 要鋪滿的範圍大小（平鋪圖層用），offset = 背景左上角在 ci 裡的位置。
func draw(ci: CanvasItem, t: float, area: Vector2, offset := Vector2.ZERO) -> void:
	for L in layers:
		var fr: Array = L["frames"]
		var tex: Texture2D = fr[int(t * float(L["fps"])) % fr.size()]
		if L["tileable"]:
			var w := tex.get_width()
			var h := tex.get_height()
			var sc: Vector2 = L["scroll"] * t
			var ox := int(fposmod(sc.x, w)) - w
			var oy := int(fposmod(sc.y, h)) - h
			var y := oy
			while y < area.y:
				var x := ox
				while x < area.x:
					ci.draw_texture(tex, offset + Vector2(x, y))
					x += w
				y += h
		else:
			for p in L["positions"]:
				ci.draw_texture(tex, offset + p)


## 調色盤置換 shader（色調表 luts[name]）；沒有該表時回傳 null。
static func lut_material(lut_name: String) -> ShaderMaterial:
	var luts = Art.manifest("bg").get("luts", {})
	if not (luts is Dictionary) or not luts.has(lut_name):
		return null
	var th: Theme = load("res://scripts/ui/ui_kit.gd").theme()
	var src: Array = []
	var dst: Array = []
	for k in luts[lut_name]:
		var a := _color(th, str(k))
		var b := _color(th, str(luts[lut_name][k]))
		if a.a > 0.0 and b.a > 0.0:
			src.append(a)
			dst.append(b)
	if src.is_empty():
		return null
	while src.size() < 48:
		src.append(Color(0, 0, 0, 0))
		dst.append(Color(0, 0, 0, 0))
	var m := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = SWAP_SHADER
	m.shader = sh
	m.set_shader_parameter("count", mini(48, luts[lut_name].size()))
	m.set_shader_parameter("src", src.slice(0, 48))
	m.set_shader_parameter("dst", dst.slice(0, 48))
	return m


static func _color(th: Theme, short: String) -> Color:
	var ramp: String = RAMP_PREFIX.get(short.substr(0, 1), "")
	var key := ramp + short.substr(1)
	if ramp == "" or not th.has_color(key, "Palette"):
		return Color(0, 0, 0, 0)
	return th.get_color(key, "Palette")
