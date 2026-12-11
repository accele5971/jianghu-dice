## 美術素材讀取（docs/dev/art_contract.md）。所有介面腳本經由這裡取圖，缺檔時回傳 null／空陣列，
## 由呼叫端退回程式繪製的佔位圖（不可當掉）。
##   Art.tex("bg/title.png")                 單張（已匯入的 res:// 資源優先，否則直接讀 PNG）
##   Art.frames("fx/snow")                   逐格動畫：snow_0.png、snow_1.png…（也接受從 1 起算）
##   Art.portrait("lei_zhenyue", "angry")    立繪，缺表情時退回 calm
##   Art.sheet("disciple_m")                 角色小人 sprite sheet（見 Sheet）
## 測試可用 Art.set_base("user://…") 指向別的素材根目錄（"" = 視為全部缺檔）。
extends RefCounted

const DEFAULT_BASE := "res://assets"

## 說話者 id（Ink # speaker:）→ 立繪／小人用的角色 id。
const SPEAKER_CHAR := {"disciple": "yan_gui_m", "master": "shen_hanzhou"}
## 說話者 id → 名牌代表色（assets/ui/nameplate_<id>.png）。
const SPEAKER_PLATE := {"disciple": "yan_gui", "master": "shen_hanzhou", "yan_gui_m": "yan_gui", "yan_gui_f": "yan_gui"}
## 徒弟的小人 id（尚無性別選擇；見 ui.md）。
const DISCIPLE_SPRITE := "disciple_m"
const DISCIPLE_PORTRAIT := "yan_gui_m"

static var base := DEFAULT_BASE
static var _cache := {}
static var _json := {}


static func set_base(path: String) -> void:
	base = path
	clear_cache()


static func clear_cache() -> void:
	_cache.clear()
	_json.clear()


static func full(rel: String) -> String:
	return base.path_join(rel)


static func has(rel: String) -> bool:
	return tex(rel) != null


static func tex(rel: String) -> Texture2D:
	if _cache.has(rel):
		return _cache[rel]
	var t: Texture2D = null
	if base != "":
		var p := full(rel)
		if p.begins_with("res://") and ResourceLoader.exists(p):
			t = load(p) as Texture2D
		if t == null and FileAccess.file_exists(p):
			# 尚未匯入（其他美術剛放進來）或測試用的 user:// 素材：直接讀 PNG。
			var img := Image.load_from_file(ProjectSettings.globalize_path(p) if p.begins_with("res://") else p)
			if img != null and not img.is_empty():
				t = ImageTexture.create_from_image(img)
	_cache[rel] = t
	return t


## 逐格動畫：<prefix>_0.png、_1.png…；回傳 Array[Texture2D]（缺檔 = 空陣列）。
static func frames(prefix: String) -> Array:
	var key := "frames:" + prefix
	if _cache.has(key):
		return _cache[key]
	var out: Array = []
	var start := 0 if tex(prefix + "_0.png") != null else 1
	for i in range(start, start + 64):
		var t := tex("%s_%d.png" % [prefix, i])
		if t == null:
			break
		out.append(t)
	_cache[key] = out
	return out


## 讀資料夾的 manifest.json（沒有則空字典）。
static func manifest(folder: String) -> Dictionary:
	if _json.has(folder):
		return _json[folder]
	var d := {}
	if base != "":
		var p := full(folder.path_join("manifest.json"))
		if FileAccess.file_exists(p):
			var v = JSON.parse_string(FileAccess.get_file_as_string(p))
			if v is Dictionary:
				d = v
	_json[folder] = d
	return d


## 動畫幀率：在 <folder>/manifest.json 裡找與 name 相關的 fps，找不到用 fallback。
static func fps(folder: String, name: String, fallback := 6.0) -> float:
	var m := manifest(folder)
	for key in [name, name + ".png", name + "_0.png"]:
		for holder in [m, m.get("files", {}), m.get("animations", {}), m.get("fx", {})]:
			if holder is Dictionary and holder.get(key) is Dictionary and holder[key].has("fps"):
				return float(holder[key]["fps"])
	if m.has("fps") and (m["fps"] is float or m["fps"] is int):
		return float(m["fps"])
	return fallback


static func ui(name: String) -> Texture2D:
	return tex("ui/" + name)


static func icon(name: String) -> Texture2D:
	return tex("ui/icon_%s.png" % name)


static func portrait_char(speaker: String) -> String:
	return SPEAKER_CHAR.get(speaker, speaker)


## 立繪：<char>_<expr>.png；缺該表情時退回 calm；說話者沒有立繪時回傳 null。
static func portrait(speaker: String, expr := "calm") -> Texture2D:
	if speaker == "":
		return null
	var c := portrait_char(speaker)
	var t := tex("portraits/%s_%s.png" % [c, expr if expr != "" else "calm"])
	if t == null and expr != "calm":
		t = tex("portraits/%s_calm.png" % c)
	return t


static func nameplate(speaker: String) -> Texture2D:
	var id: String = SPEAKER_PLATE.get(speaker, speaker)
	var t := ui("nameplate_%s.png" % id)
	return t if t != null else ui("nameplate_default.png")


static func nameplate_text_color(speaker: String, fallback: Color) -> Color:
	var id: String = SPEAKER_PLATE.get(speaker, speaker)
	var files: Dictionary = manifest("ui").get("files", {})
	var e = files.get("nameplate_%s.png" % id, files.get("nameplate_default.png", {}))
	if e is Dictionary and e.has("text"):
		return Color(str(e["text"]))
	return fallback


static func sheet(id: String):
	var t := tex("sprites/%s.png" % id)
	if t == null:
		return null
	var S = load("res://scripts/ui/widgets/sprite_sheet.gd")
	return S.new(t, manifest("sprites"), id)


static func cutin(id: String) -> Texture2D:
	return tex("cutin/%s.png" % id)
