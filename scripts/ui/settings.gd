## 介面設定（存在 user://settings.cfg，與存檔分開；換存檔不影響）。
##   Settings.cutin_mode()            "all" 全部播放 / "first" 每場只播首次（預設）/ "off" 關閉
##   Settings.set_cutin_mode("all")
extends RefCounted

const CUTIN_MODES := ["first", "all", "off"]
const CUTIN_NAMES := {"all": "全部播放", "first": "每場首次", "off": "關閉"}

static var path := "user://settings.cfg"
static var _cfg: ConfigFile = null


static func _load() -> ConfigFile:
	if _cfg == null:
		_cfg = ConfigFile.new()
		_cfg.load(path)  # 沒有檔案時保持空白
	return _cfg


static func use_file(new_path := "") -> void:
	if new_path != "":
		path = new_path
	_cfg = null


static func cutin_mode() -> String:
	var m := str(_load().get_value("duel", "cutin", "first"))
	return m if m in CUTIN_MODES else "first"


static func set_cutin_mode(m: String) -> void:
	if not (m in CUTIN_MODES):
		return
	_load().set_value("duel", "cutin", m)
	_cfg.save(path)


static func next_cutin_mode() -> String:
	var i := CUTIN_MODES.find(cutin_mode())
	var m: String = CUTIN_MODES[(i + 1) % CUTIN_MODES.size()]
	set_cutin_mode(m)
	return m
