## 江湖地圖與闖蕩。
## args.mode："view"（只看）、"expedition"（月底選地點，done → {action:"start", location, companion} 或 {action:"skip"}）、
##            "path"（選路，args.options、args.segment；done → {action:"path", index} 或 {action:"return"}）。
extends "res://scripts/ui/screens/screen_base.gd"

const LocView = preload("res://scripts/ui/widgets/loc_view.gd")

const TERRAIN_NAMES := {"desert": "沙漠", "river": "河岸", "mountain_road": "山路", "town": "城鎮", "ruins": "廢墟", "canyon": "峽谷"}
const REASON_TEXT := {"locked": "尚未開放", "not_enough_silver": "路費不足", "exhausted": "氣血耗盡",
	"story_month": "本月主線另有安排", "story_only": "只在主線造訪", "companion_unavailable": "同行者不可用"}

var selected := ""
var companion_idx := -1


func build() -> void:
	match args.get("mode", "view"):
		"path":
			_build_path()
		_:
			_build_list()


func _build_list() -> void:
	var exp = session.expedition
	var mode: String = args.get("mode", "view")
	header("月底闖蕩" if mode == "expedition" else "江湖地圖", mode == "view")
	var locs: Array = exp.list_locations()
	if mode == "view" and selected == "":
		# 只看地圖時預設選最近的已開放地點，讓插圖一打開就看得到
		for loc in locs:
			if loc["unlocked"] and not loc["story_only"] and int(loc["ring"]) == 1:
				selected = loc["id"]
				break
	if mode == "expedition":
		var st := UI.hbox(6)
		body.add_child(st)
		st.add_child(UI.label("氣血%d" % int(session.state.get_value("state.hp"))))
		st.add_child(UI.icon_label("silver", "%d兩" % int(session.state.get_value("res.silver")), "LabelGold"))
	# 選中地點的插圖（loc_<id>，裁中央 176×88）；缺檔時不顯示
	if selected != "":
		var nm := ""
		for loc in locs:
			if loc["id"] == selected:
				nm = str(loc["name"])
		var lv = LocView.make(selected, UI.W - 4, 88, nm)
		if lv.has_art():
			body.add_child(lv)
		else:
			lv.free()
	var list := scroll_list()
	_scroll_to_bottom.call_deferred(list.get_parent())
	# 企劃：直式長捲軸，風沙渡在最下方、中州在最上方 → 依圈數由遠到近排列。
	locs.sort_custom(func(x, y): return int(x["ring"]) > int(y["ring"]))
	var last_ring := -1
	for loc in locs:
		if loc["story_only"]:
			continue
		if int(loc["ring"]) != last_ring:
			last_ring = int(loc["ring"])
			list.add_child(UI.label(["", "近郊（免費）", "中程", "遠方"][clampi(last_ring, 0, 3)], "LabelMuted"))
		var cost := "免費" if int(loc["cost"]) == 0 else "%d兩" % int(loc["cost"])
		var text: String
		if loc["unlocked"]:
			text = "%s%s　%s　%s\n%s　事件%d/%d%s" % ["", loc["name"], UI.stars(int(loc["risk_stars"])), cost,
				TERRAIN_NAMES.get(loc["terrain"], ""), int(loc["events_seen"]), int(loc["events_total"]),
				"　已攻克" if loc["cleared"] else ""]
			if str(loc["season_note"]) != "":
				text += "\n" + str(loc["season_note"])
		else:
			text = "%s　霧氣未散" % loc["name"]
		var b := UI.button(text, _select.bind(loc["id"]), "ButtonCard")
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.disabled = not loc["unlocked"]
		list.add_child(b)
		if loc["id"] == selected:
			# 選中：選項高亮框（藤黃底、朱色角括）
			var sel := UI.theme().get_stylebox("hover", "ButtonChoice")
			b.add_theme_stylebox_override("normal", sel)
			b.add_theme_stylebox_override("hover", sel)
	if mode != "expedition":
		return
	var comps: Array = exp.available_companions()
	var cname := "無"
	if companion_idx >= 0 and companion_idx < comps.size():
		cname = UI.NPC_NAMES.get(comps[companion_idx], comps[companion_idx])
	var cb := UI.button("同行：%s%s" % [cname, "" if not comps.is_empty() else "（好感 40 可同行）"], _cycle_companion.bind(comps.size()))
	cb.disabled = comps.is_empty()
	body.add_child(cb)
	var row := UI.hbox()
	body.add_child(row)
	var go := UI.button("出發", _go, "ButtonMain")
	go.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var check: Dictionary = exp.can_start(selected, _companion_id()) if selected != "" else {"ok": false, "reason": ""}
	go.disabled = not check["ok"]
	if selected != "" and not check["ok"]:
		go.text = REASON_TEXT.get(check["reason"], check["reason"])
	row.add_child(go)
	var skip := UI.button("本月不出門", func(): emit_done({"action": "skip"}))
	row.add_child(skip)


## 風沙渡在最下方：一打開就捲到底（近郊）。
func _scroll_to_bottom(sc: ScrollContainer) -> void:
	if not is_instance_valid(sc) or not is_inside_tree():
		return
	await get_tree().process_frame
	if is_instance_valid(sc):
		sc.scroll_vertical = int(sc.get_v_scroll_bar().max_value)


func _companion_id() -> String:
	var comps: Array = session.expedition.available_companions()
	if companion_idx >= 0 and companion_idx < comps.size():
		return comps[companion_idx]
	return ""


func _select(id: String) -> void:
	selected = id
	rebuild()


func _cycle_companion(n: int) -> void:
	companion_idx += 1
	if companion_idx >= n:
		companion_idx = -1
	rebuild()


func _go() -> void:
	emit_done({"action": "start", "location": selected, "companion": _companion_id()})


func _build_path() -> void:
	var exp = session.expedition
	var loc: Dictionary = exp.location
	header("%s　第%d段" % [loc.get("name", ""), int(args.get("segment", 0)) + 1], false)
	var lv = LocView.make(str(loc.get("id", "")), UI.W - 4, 92, "", true)
	if lv.has_art():
		body.add_child(lv)
	else:
		lv.free()
	var st := UI.hbox(6)
	body.add_child(st)
	st.add_child(UI.label("氣血%d" % int(session.state.get_value("state.hp"))))
	st.add_child(UI.icon_label("silver", "本趟+%d兩" % int(args.get("silver", 0)), "LabelGold"))
	body.add_child(UI.label("前方岔路，路標上畫著：", "LabelMuted"))
	var opts: Array = args.get("options", [])
	for i in opts.size():
		var o: Dictionary = opts[i]
		var text := "%s\n路標：%s" % [o.get("name", ""), o.get("hint", "")]
		if str(o.get("label", "")) != "":
			text = "【%s】" % o["label"] + text
		var b := UI.button(text, func(): emit_done({"action": "path", "index": i}), "ButtonCard")
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size = Vector2(0, 40)
		body.add_child(b)
	body.add_child(UI.spacer())
	var back := UI.button("就此回程", func(): emit_done({"action": "return"}))
	back.disabled = not exp.can_return()
	body.add_child(back)
