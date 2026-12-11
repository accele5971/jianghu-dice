## 主控：畫面切換與遊戲流程（標題 → 主畫面 → 日程 → 時段與事件 → 週末／月結／闖蕩／考校）。
## 畫面分三層：screen_root（主畫面）、overlay_root（過招、闖蕩、帳本、考校）、dialogue（文字框）。
## core 的同步回呼（闖蕩過招、月底闖蕩）經 BlockingBridge 在工作執行緒執行，需要介面時回到主執行緒。
extends Control

const UI = preload("res://scripts/ui/ui_kit.gd")
const Art = preload("res://scripts/ui/art.gd")
const GameSession = preload("res://scripts/game/game_session.gd")
const BlockingBridge = preload("res://scripts/game/blocking_bridge.gd")
const InkBridge = preload("res://scripts/core/ink_bridge.gd")
const Calendar = preload("res://scripts/core/calendar.gd")
const DialogueScene = preload("res://scenes/ui/dialogue_box.tscn")

const SCREENS := {
	"title": "res://scenes/screens/title.tscn",
	"hub": "res://scenes/screens/hub.tscn",
	"schedule": "res://scenes/screens/schedule.tscn",
	"duel": "res://scenes/screens/duel.tscn",
	"map": "res://scenes/screens/map.tscn",
	"inn": "res://scenes/screens/inn.tscn",
	"stats": "res://scenes/screens/stats.tscn",
	"exam": "res://scenes/screens/exam.tscn",
}
const SLOT_NAMES := ["一", "二", "三", "四"]
const REASON_TEXT := {"forced_rest": "累倒之後，強制休養。", "ill": "還在病中，只能休息。", "illness": "病倒了！改為休息。",
	"collapse": "累倒了！得休息一週。"}
const SEGMENT_NAMES := {"fight": "過招", "event": "事件", "explore": "探索", "rest": "休整", "boss": "頭目", "main_event": "主事件"}
## 開局問答（04 養成系統「依開局問答微調」）：顯示文字對應 growth.json 的 opening_profiles。
const OPENING := [["總捧著撿來的舊書看", "default"], ["愛爬上屋頂看星星", "nimble"], ["愛幫忙招呼客人", "warm"], ["見了誰都不怕生", "bold"]]

var session
var bridge
var screen_root: Control
var overlay_root: Control
var dialogue
var current: Control
var overlays: Array = []
var last_plan: Array = []
## 一週流程進行中（開發用自動操作據此判斷是否回到主畫面）。
var busy := false
var _toast: Label


func _ready() -> void:
	theme = UI.theme()
	UI.fill(self)
	screen_root = Control.new()
	UI.fill(screen_root)
	add_child(screen_root)
	overlay_root = Control.new()
	UI.fill(overlay_root)
	overlay_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(overlay_root)
	dialogue = DialogueScene.instantiate()
	add_child(dialogue)
	_toast = UI.label("", "LabelLight")
	_toast.position = Vector2(40, 150)
	_toast.size = Vector2(UI.W - 80, 18)
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast.add_theme_stylebox_override("normal", UI.theme().get_stylebox("panel", "PanelDark"))
	_toast.visible = false
	add_child(_toast)
	bridge = BlockingBridge.new()
	bridge.requested.connect(_on_bridge_request)
	session = GameSession.new()
	_start.call_deferred()


func _start() -> void:
	# inkgd 需要根節點下的 __InkRuntime；主場景就緒後才能建立（見 docs/dev/story.md）。
	InkBridge.ensure_runtime()
	var driver := _driver_mode()
	if driver != "":
		var D = load("res://scripts/ui/screenshot_driver.gd")
		var d = D.new()
		add_child(d)
		d.run(self, driver)
		return
	title_loop()


func _driver_mode() -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shots") or a.begins_with("--robot") or a.begins_with("--preview"):
			return a
	return ""


# --------------------------------------------------------------------------- #
# 畫面
# --------------------------------------------------------------------------- #

func show_screen(name: String, args: Dictionary = {}) -> Control:
	if current != null:
		current.queue_free()
	var s: Control = load(SCREENS[name]).instantiate()
	screen_root.add_child(s)
	s.setup(self, args)
	current = s
	return s


func open_overlay(name: String, args: Dictionary = {}) -> Control:
	var s: Control = load(SCREENS[name]).instantiate()
	overlay_root.add_child(s)
	s.setup(self, args)
	overlays.append(s)
	return s


func overlay(name: String, args: Dictionary = {}) -> Variant:
	var s := open_overlay(name, args)
	var r = await s.done
	overlays.erase(s)
	s.queue_free()
	return r


func toast(text: String) -> void:
	_toast.text = text
	_toast.visible = true
	await get_tree().create_timer(1.2).timeout
	_toast.visible = false


func top_screen() -> Control:
	return overlays.back() if not overlays.is_empty() else current


# --------------------------------------------------------------------------- #
# 主流程
# --------------------------------------------------------------------------- #

func title_loop() -> void:
	while true:
		var s := show_screen("title", {"has_save": GameSession.has_save()})
		var r = await s.done
		if r == "new":
			await new_game_flow()
		elif r == "continue":
			if not session.load_game():
				continue
			wire_session()
		var back_to_title: bool = await hub_loop()
		if not back_to_title:
			return


func new_game_flow(profile := "", seed := -1) -> void:
	dialogue.open("序　雪夜")
	await dialogue.show_screen("", ["那年冬天，風沙渡下了一場大雪。", "歸雁客棧門口，蜷著一個孩子。"])
	await dialogue.show_screen("師父", ["……進來吧，灶上還有熱粥。"])
	if profile == "":
		var texts: Array = []
		for o in OPENING:
			texts.append(o[0])
		var idx: int = await dialogue.show_choices(texts, ["這孩子住下之後，", "最常做的事是——"])
		profile = OPENING[idx][1]
	session.new_game(profile, seed)
	wire_session()
	last_plan = default_plan()
	await dialogue.show_screen("", ["從此，客棧裡多了一個小徒弟。", "師父給他取名「%s」。" % session.disciple_name])
	dialogue.close()


func wire_session() -> void:
	session.fight_handler = func(enemy_id: String, ctx: Dictionary): return bridge.ask("duel", {"enemy_id": enemy_id, "ctx": ctx})
	session.event_handler = func(event_id: String, ctx: Dictionary): return bridge.ask("event", {"event_id": event_id, "ctx": ctx})
	session.month_end_handler = func(m: int, settlement: Dictionary): return bridge.ask("month_end", {"month": m, "settlement": settlement})
	session.story.resolve_fight = Callable()
	if last_plan.is_empty():
		last_plan = default_plan()


func default_plan() -> Array:
	return [
		{"activity": "train_attr", "attr": "agility"},
		{"activity": "master_guidance", "attr": "constitution"},
		{"activity": "study"},
		{"activity": "chores"},
	]


## 回傳 true 表示回到標題。
func hub_loop() -> bool:
	while true:
		var s := show_screen("hub")
		var r = await s.done
		match r:
			"schedule":
				var sc := show_screen("schedule", {"plan": last_plan})
				var plan = await sc.done
				if plan != null:
					last_plan = plan
					show_screen("hub", {"night": true})
					await play_week(plan)
			"inn":
				await show_screen("inn").done
			"stats":
				await show_screen("stats").done
			"map":
				await show_screen("map", {"mode": "view"}).done
			"save":
				toast("已存檔" if session.save_game() else "存檔失敗")
			"title":
				return true
	return true


func play_week(plan: Array) -> void:
	busy = true
	var title := UI.date_text(session.month(), session.week())
	var begin: Dictionary = session.begin_week(plan)
	if int(begin["canceled"]) > 0:
		dialogue.open(title)
		await dialogue.show_screen("", ["這一週有 %d 個時段取消了。" % int(begin["canceled"])])
	for rec in begin["events"]:
		await play_event(rec)
	while session.has_next_slot():
		var r: Dictionary = session.run_slot()
		dialogue.open(title)
		await dialogue.show_screen("", slot_lines(r), slot_fx(r))
		if not r["event"].is_empty():
			await play_event(r["event"])
	dialogue.close()
	var rep: Dictionary = await bridge.run(session.end_week)
	if not rep.get("quarter", {}).is_empty():
		var q := Calendar.quarter_of(int(rep["calendar"]["month"]))
		var choice = await overlay("exam", {"quarter": rep["quarter"], "quarter_no": q})
		if choice is Dictionary:
			session.set_teaching_policy(choice["teach"])
			session.set_inn_policy(choice["inn"])
	if rep["calendar"].get("game_ended", false):
		dialogue.open("出師")
		await dialogue.show_screen("", ["三年過去了。", "%s收拾好行囊，站在客棧門口。" % session.disciple_name, "（結局判定尚未實作）"])
		dialogue.close()
	session.save_game()
	show_screen("hub")
	busy = false


func slot_lines(r: Dictionary) -> Array:
	var lines: Array = ["第%s時段：%s" % [SLOT_NAMES[int(r["slot"])], session.activity_name(r["activity"])]]
	var reason: String = r.get("replaced_reason", "")
	if reason != "":
		if REASON_TEXT.has(reason):
			lines.append(REASON_TEXT[reason])
		else:
			lines.append("%s做不成，改為休息。" % session.activity_name(r["planned"]))
	var res: Dictionary = r["result"]
	var g := UI.gains_text(res.get("gains", {}))
	if float(res.get("art_xp", 0.0)) > 0.0:
		var art_id := str(res.get("params", {}).get("art", ""))
		g += ("　" if g != "" else "") + "%s熟練%s" % [session.arts.get_art(art_id).get("name", ""), UI.fmt_num(snappedf(float(res["art_xp"]), 1.0))]
	if g != "":
		lines.append(g)
	return lines


func slot_fx(r: Dictionary) -> String:
	var res: Dictionary = r["result"]
	var parts: Array = ["疲勞" + UI.fmt_num(res.get("fatigue", 0)), "心境" + UI.fmt_num(res.get("mood", 0))]
	if int(res.get("silver", 0)) != 0:
		parts.append("銀" + UI.fmt_num(res["silver"]))
	return "　".join(parts)


## 逐步播放一則事件或主線章節。回傳 {completed, effects}。
func play_event(rec: Dictionary) -> Dictionary:
	if not session.begin_event(rec):
		return {"completed": false, "effects": [], "pending": true}
	var title := str(rec.get("name", ""))
	if title == "" and rec.get("category", "") == "main":
		title = "第 %d 章" % int(rec.get("chapter", session.month()))
	dialogue.open(title)
	var cg := event_cg(rec)
	dialogue.set_cg(cg)
	var out := {"completed": false, "effects": []}
	for _i in 5000:
		var step: Dictionary = session.story.next_step()
		match step["type"]:
			"screen":
				var sid := str(step.get("speaker", ""))
				await dialogue.show_screen(UI.speaker_name(sid, session.disciple_name), step["lines"], UI.effects_text(step["effects"]),
					sid, speaker_expression(step))
			"choices":
				var texts: Array = []
				for c in step["choices"]:
					texts.append(c["text"])
				var idx: int = await dialogue.show_choices(texts)
				session.story.choose(int(step["choices"][idx]["index"]))
			"fight":
				dialogue.close()
				var result: Dictionary = await run_duel(step["enemy_id"], step["context"])
				session.story.submit_fight_result(result)
				dialogue.open(title)
				dialogue.set_cg(cg)
			"end":
				out = {"completed": true, "effects": step["effects"]}
				break
	dialogue.close()
	session.history.append({"type": "event", "id": rec.get("id", ""), "month": session.month(), "completed": out["completed"]})
	return out


## 章節插圖 assets/cg/<knot>.png（主線章節以章節 knot、其他事件以事件 id 找圖；缺檔 = null）。
func event_cg(rec: Dictionary) -> Texture2D:
	var keys := [str(rec.get("knot", "")), str(rec.get("ink_knot", "")), str(rec.get("id", ""))]
	if rec.get("category", "") == "main":
		keys.push_front(session.story.chapter_knot(int(rec.get("chapter", session.month()))))
	for key in keys:
		if key != "":
			var t := Art.tex("cg/%s.png" % key)
			if t != null:
				return t
	return null


## 表情：ink_bridge 的 screen 步驟目前沒有表情欄位（見 ui.md「core 介面問題」），預設 calm；
## 若之後加上 step.expression 或 step.tags 內的 "expr:<表情>" 就直接採用。
static func speaker_expression(step: Dictionary) -> String:
	if step.has("expression"):
		return str(step["expression"])
	for tag in step.get("tags", []):
		if str(tag).begins_with("expr:"):
			return str(tag).substr(5).strip_edges()
	return "calm"


## 過招地形：闖蕩以地點的 terrain，劇情過招（Ink # fight）預設在客棧（duel_inn）。
func duel_terrain(ctx: Dictionary) -> String:
	var loc_id := str(ctx.get("location_id", ""))
	if loc_id != "":
		for loc in session.expedition.list_locations():
			if loc["id"] == loc_id:
				return str(loc.get("terrain", "desert"))
	return str(ctx.get("terrain", "inn"))


func run_duel(enemy_id: String, ctx: Dictionary) -> Dictionary:
	var c = session.create_duel(enemy_id, ctx)
	var r = await overlay("duel", {"combat": c, "terrain": duel_terrain(ctx), "enemy_id": enemy_id})
	var res: Dictionary = r if r is Dictionary else c.get_result()
	session.history.append({"type": "fight", "enemy_id": enemy_id, "won": res.get("won", false), "rounds": res.get("rounds", 0)})
	return res


# --------------------------------------------------------------------------- #
# 工作執行緒的請求（闖蕩過招、闖蕩事件、月底）
# --------------------------------------------------------------------------- #

func _on_bridge_request(req: Dictionary) -> void:
	var p: Dictionary = req["payload"]
	match req["kind"]:
		"duel":
			bridge.answer(req, await run_duel(p["enemy_id"], p["ctx"]))
		"event":
			var rec: Dictionary = session.story.get_event(p["event_id"])
			if rec.is_empty() or not session.is_event_playable(rec):
				bridge.answer(req, {"completed": true, "effects": [], "pending": true})
			else:
				bridge.answer(req, await play_event(rec))
		"month_end":
			bridge.answer(req, await month_end_flow(int(p["month"]), p["settlement"]))
		_:
			bridge.answer(req, null)


## 月底：帳本 → 闖蕩（在 schedule.end_week() 的工作執行緒等待期間執行）。
func month_end_flow(m: int, settlement: Dictionary) -> Dictionary:
	await overlay("inn", {"ledger": true, "settlement": settlement})
	if session.is_game_over() or m >= Calendar.MONTHS:
		return {"skipped": "game_over"}
	var exp = session.expedition
	var ov: Dictionary = exp.story_override(m)
	if not ov.is_empty():
		dialogue.open("月底")
		await dialogue.show_screen("", ["本月另有主線任務：%s。" % ov.get("note", ""), "（章節內容待補，這個月不闖蕩。）"])
		dialogue.close()
		return {"skipped": "story_month", "knot": ov.get("ink_knot", "")}
	var pick = await overlay("map", {"mode": "expedition"})
	if not (pick is Dictionary) or pick.get("action", "") != "start":
		return {"skipped": "player"}
	if not exp.start(pick["location"], pick.get("companion", "")):
		return {"skipped": "cannot_start"}
	var silver := 0
	while not exp.is_finished():
		var pr = await overlay("map", {"mode": "path", "options": exp.get_options(), "segment": exp.segment_index, "silver": silver})
		if pr.get("action", "") == "return":
			exp.return_home()
			break
		var seg: Dictionary = await bridge.run(exp.choose_path.bind(int(pr["index"])))
		for e in seg.get("effects", []):
			if e.get("key") == "res.silver" and e.get("op") == "add" and float(e.get("value", 0)) > 0:
				silver += int(e["value"])
		await show_segment(seg)
	var summary: Dictionary = exp.get_summary()
	await show_summary(summary)
	session.history.append({"type": "expedition", "month": m, "location": summary.get("location_id", ""), "outcome": summary.get("outcome", "")})
	return summary


func show_segment(seg: Dictionary) -> void:
	var lines: Array = []
	lines.append("【%s】" % SEGMENT_NAMES.get(seg.get("type", ""), seg.get("type", "")))
	for f in seg.get("fights", []):
		var en := str(session.arts.get_enemy(f["enemy_id"]).get("name", f["enemy_id"]))
		if f.get("skipped", false):
			lines.append("同行者帶路，避開了%s。" % en)
		else:
			lines.append("與%s交手：%s。" % [en, "勝" if f["won"] else "敗"])
	match seg.get("type", ""):
		"explore":
			lines.append("找到了些東西。" if seg.get("explore_success", false) else "搜了一圈，一無所獲。")
		"rest":
			lines.append("生火歇腳，喘了口氣。")
		"event":
			if seg.get("event_pending", false):
				lines.append("路上遇見些江湖事。（內容待補）")
	if seg.has("encounter"):
		lines.append("奇遇！")
	if seg.get("cleared", false):
		lines.append("此地已經攻克！")
	if seg.get("defeated", false):
		lines.append("不支倒地……")
	dialogue.open(session.expedition.location.get("name", ""))
	await dialogue.say("\n".join(lines), "", UI.effects_text(seg.get("effects", [])))
	dialogue.close()


func show_summary(s: Dictionary) -> void:
	var outcome := {"completed": "平安歸來。", "returned": "見好就收，提早回程。", "defeated": "敗下陣來，師父出門把人接了回來。"}
	var lines: Array = [str(outcome.get(s.get("outcome", ""), ""))]
	lines.append("帶回銀兩 %d。" % int(s.get("silver_gained", 0) - s.get("silver_lost", 0)))
	if s.get("injured", false):
		lines.append("受了內傷，兩週內練功事倍功半。")
	dialogue.open("歸途")
	await dialogue.say("\n".join(lines))
	dialogue.close()
