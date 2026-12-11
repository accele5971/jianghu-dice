## 過招畫面（疊加層）：場景（背景＋兩個 32×32 小人，頭上名字與氣血）、雙方氣血與內力、對手的起勢描寫（清楚／模糊）、
## 4 招 + 守勢 + 點到為止；招式 cut-in 與短演出（見 cutin_rules.gd、widgets/cutin_player.gd、widgets/duel_view.gd）。
## args：{"combat": 已 start 的 Combat, "terrain": duel_<terrain> 背景, "enemy_id": 可選}。done 回傳 combat.get_result()。
extends "res://scripts/ui/screens/screen_base.gd"

const DuelView = preload("res://scripts/ui/widgets/duel_view.gd")
const CutinPlayer = preload("res://scripts/ui/widgets/cutin_player.gd")
const CutinRules = preload("res://scripts/ui/cutin_rules.gd")
const Settings = preload("res://scripts/ui/settings.gd")
const Art = preload("res://scripts/ui/art.gd")

var combat
var view: Dictionary = {}
var phase := "choose"   # choose | result | over
var assist_on := false
var result_lines: Array = []
var _last_classes := {}
## 本場已播放的完整 cut-in 次數（「每場只播首次」用）。
var cutins_played := 0
## 最近一回合的演出計畫（測試讀取）。
var last_plan: Dictionary = {}
var presenting := false

var _enemy_hp
var _enemy_inner
var _player_hp
var _player_inner
var _scene
var _text: Label
var _text_panel: PanelContainer
var _buttons: Array = []
var _cutin
var _hp_before := {}


func rebuild() -> void:
	# cut-in 疊加層跨回合保留（rebuild 會清掉所有子節點）
	if _cutin != null and _cutin.get_parent() == self:
		remove_child(_cutin)
	super.rebuild()
	if _cutin == null:
		_cutin = CutinPlayer.new()
	add_child(_cutin)


func build() -> void:
	combat = args["combat"]
	if view.is_empty() and not combat.is_over():
		view = combat.begin_round()
	var a: Dictionary = combat.fighter("a")
	var b: Dictionary = combat.fighter("b")

	header("過招　第%d回合" % combat.round_no, false, "頭目" if b.get("boss", false) else "")

	_scene = DuelView.new()
	_scene.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	body.add_child(_scene)
	# 過招背景只有一張：依當前季節套色調表（客棧內景不套）
	var terrain := str(args.get("terrain", "desert"))
	var lut := "" if terrain == "inn" or session == null or session.state == null else "%s_day" % str(session.state.get_value("time.season"))
	_scene.setup(terrain, a, b, Art.DISCIPLE_SPRITE, str(args.get("enemy_id", b.get("id", ""))), lut)
	if not _hp_before.is_empty():
		_scene.player_hp = _hp_before["a"]
		_scene.enemy_hp = _hp_before["b"]

	# 雙方氣血、內力（左＝徒弟，右＝對手，與場景站位一致）
	var sp := UI.panel("PanelSand")
	body.add_child(sp)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 4)
	grid.add_theme_constant_override("v_separation", 0)
	sp.add_child(grid)
	_player_hp = _small_bar("氣血", a["hp"], a["max_hp"], UI.C("vermilion"))
	_enemy_hp = _small_bar("氣血", b["hp"], b["max_hp"], UI.C("vermilion"))
	_player_inner = _small_bar("內力", a["inner"], a["max_inner"], UI.C("azure"))
	_enemy_inner = _small_bar("內力", b["inner"], b["max_inner"], UI.C("azure"))
	for x in [_player_hp, _enemy_hp, _player_inner, _enemy_inner]:
		grid.add_child(x)

	_text_panel = UI.panel()
	_text_panel.custom_minimum_size = Vector2(0, 56)
	_text_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_text_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_text_panel.gui_input.connect(_on_text_input)
	body.add_child(_text_panel)
	var tv := UI.vbox(1)
	tv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_text_panel.add_child(tv)
	if phase == "choose":
		var tag := UI.label("", "LabelAccent")
		if view.get("clear", false):
			var cls: String = view.get("opponent_class", "")
			tag.text = "看清了：【%s】%s" % [UI.CLASS_NAMES.get(cls, cls), view.get("opponent_move_name", "")]
			tag.add_theme_color_override("font_color", UI.class_color(cls).darkened(0.2))
		else:
			tag.text = "看不真切……"
			tag.theme_type_variation = "LabelMuted"
		tv.add_child(tag)
	_text = UI.label("", "", true)
	_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tv.add_child(_text)
	match phase:
		"choose":
			_text.text = str(view.get("text", ""))
		"result", "over":
			_text.text = "\n".join(result_lines)

	if phase == "over":
		var r: Dictionary = combat.get_result()
		var verdict := "勝" if r["won"] else ("平手" if r["winner"] == "draw" else "敗")
		var how: String = {"ko": "", "spared": "（點到為止）", "yield": "（認輸）", "timeout": "（久戰不下）"}.get(r["outcome"], "")
		var vrow := UI.hbox(4)
		vrow.alignment = BoxContainer.ALIGNMENT_CENTER
		body.add_child(vrow)
		var vl := UI.label(verdict, "LabelTitle")
		if r["won"]:
			vl.add_theme_color_override("font_color", UI.C("vermilion2"))
		vrow.add_child(vl)
		if how != "":
			var hl := UI.label(how, "LabelMuted")
			hl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			vrow.add_child(hl)
		var fin := UI.button("收招", func(): emit_done(combat.get_result()), "ButtonMain")
		fin.custom_minimum_size = Vector2(0, 20)
		body.add_child(fin)
		return

	if phase == "result":
		var cont := UI.button("繼續　▼", _next_round, "ButtonMain")
		cont.custom_minimum_size = Vector2(0, 20)
		body.add_child(cont)
		return

	var mgrid := GridContainer.new()
	mgrid.columns = 2
	body.add_child(mgrid)
	_buttons.clear()
	var moves: Array = view.get("moves", [])
	for i in 4:
		var b2: Button
		if i < moves.size():
			var m: Dictionary = moves[i]
			b2 = UI.button("%s\n威%d 耗%d" % [m["name"], int(m["power"]), int(m["cost"])], _act.bind({"move": m["id"]}), "ButtonCard")
			b2.disabled = not m.get("affordable", true)
			b2.icon = Art.ui("seal_%s.png" % m["class"])
			b2.add_theme_color_override("font_color", UI.C("gamboge0") if m.get("variant", false) else UI.C("ink1"))
		else:
			b2 = UI.button("（空）\n未解鎖", Callable(), "ButtonCard")
			b2.disabled = true
		b2.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b2.custom_minimum_size = Vector2(0, 30)
		b2.clip_text = true
		mgrid.add_child(b2)
		_buttons.append(b2)
	var row := UI.hbox()
	body.add_child(row)
	var guard := UI.button("守勢", _act.bind({"guard": true}))
	var spare := UI.button("點到為止", _act.bind({"spare": true}))
	spare.disabled = not view.get("can_spare", false)
	var give := UI.button("認輸", _act.bind({"yield": true}))
	for x in [guard, spare]:
		x.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(x)
		_buttons.append(x)
	if view.get("can_assist", false):
		var asb := UI.button("同行出手" if not assist_on else "同行●", _toggle_assist)
		row.add_child(asb)
		_buttons.append(asb)
	row.add_child(give)
	_buttons.append(give)


func _small_bar(label_text: String, v, m, c: Color) -> Control:
	var b = UI.bar(label_text, float(v), float(m), c)
	b.label_width = 25
	b.number_width = 16
	return b


func _act(action: Dictionary) -> void:
	if phase != "choose":
		return
	var act := action.duplicate()
	if assist_on and view.get("can_assist", false):
		act["assist"] = true
		assist_on = false
	var shifted_before: bool = combat.boss_shifted
	var fa: Dictionary = combat.fighter("a")
	var fb: Dictionary = combat.fighter("b")
	_hp_before = {"a": float(fa["hp"]) / maxf(1.0, float(fa["max_hp"])), "b": float(fb["hp"]) / maxf(1.0, float(fb["max_hp"]))}
	var summary: Dictionary = combat.resolve_round(act)
	var lines: Array = summary.get("lines", [])
	result_lines = []
	for i in range(0, maxi(0, lines.size() - 1)):
		if str(lines[i]) != "":
			result_lines.append(str(lines[i]))
	_last_classes = summary.get("classes", {})
	var seen: Array = session.cutin_yuanman_seen if session != null and "cutin_yuanman_seen" in session else []
	last_plan = CutinRules.decide(combat, session.arts, act, summary, shifted_before, seen, Settings.cutin_mode(), cutins_played)
	cutins_played += last_plan["pre"].size() + last_plan["post"].size()
	phase = "over" if combat.is_over() else "result"
	rebuild()
	_present(summary, last_plan)  # 不等待：演出在背景播放，邏輯狀態已經更新


## 一回合的演出：完整 cut-in（出招前）→ 場景出招／受擊／短演出 → 頭目換招 cut-in。
func _present(summary: Dictionary, plan: Dictionary) -> void:
	presenting = true
	var scene = _scene
	for spec in plan["pre"]:
		await _play_cutin(spec)
	if is_instance_valid(scene) and scene.is_inside_tree():
		scene.present(summary, plan["short"])
		await scene.round_presented
		if is_instance_valid(scene):
			var fa: Dictionary = combat.fighter("a")
			var fb: Dictionary = combat.fighter("b")
			scene.player_hp = float(fa["hp"]) / maxf(1.0, float(fa["max_hp"]))
			scene.enemy_hp = float(fb["hp"]) / maxf(1.0, float(fb["max_hp"]))
	for spec in plan["post"]:
		await _play_cutin(spec)
	_hp_before = {}
	presenting = false


func _play_cutin(spec: Dictionary) -> void:
	if not is_inside_tree() or _cutin == null:
		return
	var s := spec.duplicate()
	s["portrait_id"] = Art.DISCIPLE_SPRITE if spec["side"] == "a" else str(args.get("enemy_id", combat.fighter("b").get("id", "")))
	await _cutin.play(s)


## 截圖用：停在一個完整 cut-in 的停留畫面。
func preview_cutin(spec: Dictionary = {}) -> void:
	var s := {"side": "a", "kind": "variant", "name": "連環三擊", "cls": "gang", "yuanman": false, "sec": 1.0,
		"portrait_id": Art.DISCIPLE_SPRITE}
	s.merge(spec, true)
	_cutin.pose(s, 0.5)


func _toggle_assist() -> void:
	assist_on = not assist_on
	rebuild()


func _on_text_input(event: InputEvent) -> void:
	var tap: bool = (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT) \
		or (event is InputEventScreenTouch and event.pressed)
	if tap and phase == "result":
		_next_round()


func _unhandled_input(event: InputEvent) -> void:
	if phase == "result" and event.is_action_pressed("ui_accept") and not (_cutin != null and _cutin.playing):
		_next_round()


func _next_round() -> void:
	if phase != "result":
		return
	view = combat.begin_round()
	phase = "choose"
	result_lines = []
	_hp_before = {}
	rebuild()
