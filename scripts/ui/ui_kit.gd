## 介面共用工具：建立元件、顏色、顯示用名稱。所有顏色都從主題的 "Palette" 讀取。
extends RefCounted

const THEME_PATH := "res://assets/theme/main_theme.tres"
const Calendar = preload("res://scripts/core/calendar.gd")
const StatBar = preload("res://scripts/ui/widgets/stat_bar.gd")

const W := 180
const H := 320

const ATTR_IDS := ["constitution", "inner_power", "agility", "insight", "courage", "charm"]
const ATTR_NAMES := {"constitution": "根骨", "inner_power": "內力", "agility": "身法", "insight": "悟性", "courage": "膽識", "charm": "魅力"}
## 效果提示只顯示玩家看得到的數值（04 養成系統：關係與隱藏數值不顯示數字）。
const VISIBLE_KEYS := {
	"state.fatigue": "疲勞", "state.mood": "心境", "state.hp": "氣血",
	"res.silver": "銀兩", "inn.fame": "名聲",
}
const TRAIT_NAMES := {"steadfast": "剛毅", "carefree": "灑脫", "calm": "沉靜", "cunning": "狡黠"}
const NPC_NAMES := {"pei_jiuniang": "裴九娘", "bai_zhiqiu": "白知秋", "lei_zhenyue": "雷震岳", "ye_tan": "夜曇", "lu_qingshan": "陸青衫", "wen_xiaolou": "溫小樓"}
const SPEAKER_NAMES := {"master": "師父", "bandit": "馬賊"}
const CLASS_NAMES := {"gang": "剛", "rou": "柔", "kuai": "快", "guard": "守", "any": "通"}
const YEAR_NAMES := ["一", "二", "三"]

static var _theme: Theme = null


static func theme() -> Theme:
	if _theme == null:
		_theme = load(THEME_PATH)
	return _theme


static func C(name: String) -> Color:
	return theme().get_color(name, "Palette")


static func class_color(cls: String) -> Color:
	match cls:
		"gang":
			return C("vermilion")
		"rou":
			return C("azure")
		"kuai":
			return C("gamboge")
	return C("stone")


# --------------------------------------------------------------------------- #
# 元件
# --------------------------------------------------------------------------- #

static func label(text: String, variation := "", wrap := false) -> Label:
	var l := Label.new()
	l.text = text
	if variation != "":
		l.theme_type_variation = variation
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size.x = 8
	return l


static func button(text: String, cb: Callable = Callable(), variation := "") -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	if variation != "":
		b.theme_type_variation = variation
	if variation == "ButtonCard":
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if cb.is_valid():
		b.pressed.connect(cb)
	return b


static func vbox(sep := 2) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", sep)
	return v


static func hbox(sep := 2) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", sep)
	return h


static func panel(variation := "") -> PanelContainer:
	var p := PanelContainer.new()
	if variation != "":
		p.theme_type_variation = variation
	return p


static func spacer(expand := true) -> Control:
	var c := Control.new()
	if expand:
		c.size_flags_vertical = Control.SIZE_EXPAND_FILL
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return c


static func bar(label_text: String, value: float, max_value: float, color: Color, show_number := true) -> Control:
	var b = StatBar.new()
	b.setup(label_text, value, max_value, color, show_number)
	return b


static func color_rect(c: Color, w := 0, h := 0) -> ColorRect:
	var r := ColorRect.new()
	r.color = c
	r.custom_minimum_size = Vector2(w, h)
	return r


## 整個畫面大小的根節點（固定 180×320）。
static func fill(c: Control) -> void:
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


# --------------------------------------------------------------------------- #
# 文字
# --------------------------------------------------------------------------- #

static func date_text(month: int, week: int) -> String:
	var y := Calendar.year_of(month)
	var season: String = Calendar.SEASON_NAMES[Calendar.season_of(month)]
	return "第%s年%s　第%d月第%d週" % [YEAR_NAMES[clampi(y - 1, 0, 2)], season, month, week]


static func speaker_name(id: String, disciple_name := "燕歸") -> String:
	if id == "":
		return ""
	if id == "disciple":
		return disciple_name
	if NPC_NAMES.has(id):
		return NPC_NAMES[id]
	return SPEAKER_NAMES.get(id, id)


static func key_name(key: String) -> String:
	if key.begins_with("attr."):
		return ATTR_NAMES.get(key.substr(5), key)
	return VISIBLE_KEYS.get(key, "")


static func fmt_num(v: float) -> String:
	if is_equal_approx(v, roundf(v)):
		return "%+d" % int(roundf(v))
	return "%+.1f" % v


## 效果陣列 -> 「身法+1　疲勞+12」（只列玩家看得到的數值）。
static func effects_text(effects: Array) -> String:
	var parts: Array = []
	for e in effects:
		if e.get("op", "add") != "add":
			continue
		var n := key_name(str(e.get("key", "")))
		var v = e.get("value", 0)
		if n == "" or not (v is int or v is float) or is_zero_approx(float(v)):
			continue
		parts.append(n + fmt_num(float(v)))
	return "　".join(parts)


static func gains_text(gains: Dictionary) -> String:
	var parts: Array = []
	for a in gains:
		if not is_zero_approx(float(gains[a])):
			parts.append(ATTR_NAMES.get(a, a) + fmt_num(snappedf(float(gains[a]), 0.1)))
	return "　".join(parts)


static func stars(n: int, total := 5) -> String:
	return "★".repeat(n) + "☆".repeat(maxi(0, total - n))


static func band_name(bands: Array, v: float) -> String:
	for b in bands:
		if b.get("below") == null or v < float(b["below"]):
			return str(b.get("name", ""))
	return ""
