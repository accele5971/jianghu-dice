## 自動操作介面（開發用）：
##   截圖：xvfb-run godot --path . --rendering-driver opengl3 -- --shots
##         依序走過各畫面，存 540×960 PNG 到 docs/dev/screens/。
##   機器人：godot --headless --path . -- --robot=3
##         透過真正的介面流程（含工作執行緒的過招與闖蕩）自動玩 N 個月，最後印出摘要；可在 headless 下執行。
extends Node

const UI = preload("res://scripts/ui/ui_kit.gd")
const SHOTS_DIR := "res://docs/dev/screens"

var main
var session
var dir := ""
var captured := {}
var robot_plan_toggle := false
var steps := 0


func run(main_, arg: String) -> void:
	main = main_
	if arg.begins_with("--preview"):
		await preview()
	elif arg.begins_with("--robot"):
		var months := 3
		if "=" in arg:
			months = int(arg.split("=")[1])
		await robot(months)
	else:
		await shots()
	get_tree().quit()


# --------------------------------------------------------------------------- #
# 截圖
# --------------------------------------------------------------------------- #

func cap(name: String) -> void:
	if captured.has(name) or dir == "":
		return
	captured[name] = true
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.resize(UI.W * 3, UI.H * 3, Image.INTERPOLATE_NEAREST)
	var path := dir.path_join(name + ".png")
	img.save_png(path)
	print("shot ", path)


func shots() -> void:
	dir = ProjectSettings.globalize_path(SHOTS_DIR)
	DirAccess.make_dir_recursive_absolute(dir)
	main.show_screen("title", {"has_save": true})
	await _frames(3)
	await cap("01_title")

	main.new_game_flow("", 42)  # 背景協程：開局問答
	await _until(func(): return main.dialogue._choices.get_child_count() > 0, true)
	await cap("02_opening")
	main.dialogue._on_choice(1)
	await _until(func(): return not main.dialogue.visible, true)
	session = main.session

	main.show_screen("hub")
	await cap("03_hub")
	main.show_screen("schedule", {"plan": main.last_plan})
	await cap("04_schedule")
	main.current._start_pick(1)
	await cap("05_schedule_pick")

	# 快轉到第 6 月第 1 週（自動模式），再交回介面，讓第 6 章、過招、月結、闖蕩、考校都走真正的介面。
	session.fight_handler = session.auto_fight
	session.event_handler = session.auto_event
	session.month_end_handler = session.auto_month_end
	while session.month() < 6:
		session.play_week_auto(_robot_plan())
	session.inn.build(session.state, "kitchen")
	main.wire_session()
	main.hub_loop()
	await _robot_until(func(): return session.month() >= 7 and _at_hub())
	main.show_screen("inn")
	await cap("16_inn")
	main.show_screen("stats")
	await cap("17_stats")
	main.show_screen("map", {"mode": "view"})
	await _frames(3)
	await cap("18_map_view")
	# 招式 cut-in：停在停留畫面（變招「連環三擊」，徒弟版）
	var c = session.create_duel("bandit_chief", {})
	var d: Control = main.open_overlay("duel", {"combat": c, "terrain": "canyon", "enemy_id": "bandit_chief"})
	await _frames(3)
	d.preview_cutin()
	await cap("19_cutin")
	d.preview_cutin({"side": "b", "kind": "signature", "name": "禿鷲撲食", "cls": "gang", "portrait_id": "bandit_chief"})
	await cap("20_cutin_boss")
	main.overlays.erase(d)
	d.queue_free()
	main.show_screen("hub", {"night": true})
	await _frames(3)
	await cap("21_hub_night")


## 快速預覽（開發用）：不跑流程，直接建立各畫面截圖到 --out=<資料夾>（預設 user://preview）。
##   xvfb-run -a godot --path . --rendering-driver opengl3 --rendering-method gl_compatibility -- --preview --out=/tmp/x
func preview() -> void:
	dir = ProjectSettings.globalize_path("user://preview")
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			dir = a.substr(6)
	DirAccess.make_dir_recursive_absolute(dir)
	main.session.new_game("", 42)
	session = main.session
	main.wire_session()
	main.show_screen("title", {"has_save": true})
	await _frames(3)
	await cap("p_title")
	main.show_screen("hub")
	await _frames(3)
	await cap("p_hub")
	main.show_screen("hub", {"night": true})
	await _frames(3)
	await cap("p_hub_night")
	main.show_screen("schedule", {"plan": main.last_plan})
	await cap("p_schedule")
	main.current._start_pick(1)
	await cap("p_pick")
	main.show_screen("stats")
	await cap("p_stats")
	main.show_screen("inn")
	await cap("p_inn")
	main.show_screen("map", {"mode": "view"})
	await _frames(3)
	await cap("p_map")
	main.show_screen("hub", {"night": true})
	main.dialogue.open("第 6 章　鏢隊過境")
	main.dialogue.show_screen("雷震岳", ["「掌櫃的！十六個人、十六匹馬！」", "「有酒有肉，儘管往上端！」"], "膽識+2", "lei_zhenyue")
	await _frames(3)
	await cap("p_dialogue")
	main.dialogue.show_screen("燕歸", ["師父，外面好多馬！"], "", "disciple")
	await _frames(3)
	await cap("p_dialogue2")
	main.dialogue._tap()
	main.dialogue.show_choices(["出手相助", "跑去報信", "幫忙藏貨"])
	await _frames(3)
	await cap("p_choices")
	main.dialogue._on_choice(0)
	main.dialogue.close()
	var c = session.create_duel("horse_bandit", {})
	var d: Control = main.open_overlay("duel", {"combat": c, "terrain": "inn"})
	await _frames(4)
	await cap("p_duel")
	if d.has_method("preview_cutin"):
		d.preview_cutin()
		await _frames(20)
		await cap("p_cutin")


func _at_hub() -> bool:
	return not main.busy and main.overlays.is_empty() and not main.dialogue.visible and main.current != null \
		and main.current.get_script().resource_path.get_file() == "hub.gd"


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


## 等到條件成立；tap = true 時順手點掉文字框。
func _until(cond: Callable, tap := false, max_frames := 600) -> void:
	for i in max_frames:
		if cond.call():
			return
		if tap and main.dialogue._waiting_tap:
			main.dialogue._tap()
		await get_tree().process_frame
	push_error("driver: condition not met")


# --------------------------------------------------------------------------- #
# 機器人
# --------------------------------------------------------------------------- #

func robot(months: int) -> void:
	main.new_game_flow("", 7)
	await _robot_until(func(): return not main.dialogue.visible and main.session.state != null)
	session = main.session
	var target: int = session.month() + months
	main.hub_loop()
	await _robot_until(func(): return session.month() >= target and _at_hub(), 200000)
	var counts := {}
	for h in session.history:
		counts[h["type"]] = int(counts.get(h["type"], 0)) + 1
	print("ROBOT month=%d week=%d silver=%d hp=%d steps=%d" % [session.month(), session.week(),
		int(session.state.get_value("res.silver")), int(session.state.get_value("state.hp")), steps])
	print("ROBOT history ", counts)
	for h in session.history:
		if h["type"] in ["event", "expedition", "month_end"]:
			print("ROBOT ", h)
	print("ROBOT ch06 seen=", session.state.get_value("flag.seen_act1_ch06"), " ink_errors=", session.story.bridge.errors)


func _robot_until(cond: Callable, max_steps := 20000) -> void:
	for i in max_steps:
		await get_tree().process_frame
		if cond.call():
			return
		await _robot_step()
	push_error("robot: gave up")


func _robot_plan() -> Array:
	if session != null and int(session.state.get_value("state.fatigue")) >= 45:
		return [{"activity": "rest"}, {"activity": "meditate"}, {"activity": "study"}, {"activity": "chores"}]
	return [{"activity": "train_attr", "attr": "agility"}, {"activity": "train_art", "art": "basic_fist"},
		{"activity": "master_guidance", "attr": "agility"}, {"activity": "socialize"}]


func _robot_step() -> void:
	steps += 1
	var d = main.dialogue
	var top: Control = main.top_screen()
	var kind := ""
	if top != null and is_instance_valid(top) and top.get_script() != null:
		kind = top.get_script().resource_path.get_file()
	# 文字框在最上層
	if d.visible:
		if d._waiting_tap:
			if d._name_plate.visible:
				await cap("06_dialogue")
			elif d._title.text.begins_with("第") and "時段" in "\n".join([d._text.text]):
				await cap("07_slot_result")
			d._tap()
			return
		if d._choices.get_child_count() > 0:
			await cap("08_choices")
			d._on_choice(0)
			return
		return
	match kind:
		"duel.gd":
			match top.phase:
				"choose":
					await cap("09_duel")
					top._act(_duel_action(top))
				"result":
					await cap("10_duel_result")
					top._next_round()
				"over":
					await cap("11_duel_over")
					top.emit_done(top.combat.get_result())
		"map.gd":
			if top.args.get("mode", "") == "expedition":
				var loc: String = session.auto_pick_location()
				if loc == "" or int(session.state.get_value("state.hp")) < 30:
					top.emit_done({"action": "skip"})
				else:
					top._select(loc)
					await cap("13_map_expedition")
					top.emit_done({"action": "start", "location": loc, "companion": ""})
			elif top.args.get("mode", "") == "path":
				await cap("14_path")
				if session.expedition.can_return() and int(session.state.get_value("state.hp")) < 35:
					top.emit_done({"action": "return"})
				else:
					top.emit_done({"action": "path", "index": 0})
			else:
				top.emit_done(null)
		"inn.gd":
			if top.args.get("ledger", false):
				await cap("12_ledger")
				top.emit_done("continue")
		"exam.gd":
			await cap("15_exam")
			top.emit_done({"teach": "strict", "inn": "honest"})
		"schedule.gd":
			top.emit_done(_robot_plan())
		"hub.gd":
			top.emit_done("schedule")


## 清楚時出克制招，模糊時隨便出第一招付得起的招式。
func _duel_action(screen) -> Dictionary:
	var view: Dictionary = screen.view
	var moves: Array = view.get("moves", [])
	if view.get("can_spare", false):
		return {"spare": true}
	var want := ""
	if view.get("clear", false):
		want = {"gang": "kuai", "rou": "gang", "kuai": "rou"}.get(view.get("opponent_class", ""), "")
	for m in moves:
		if m.get("affordable", true) and (want == "" or m["class"] == want):
			return {"move": m["id"]}
	for m in moves:
		if m.get("affordable", true):
			return {"move": m["id"]}
	return {"guard": true}
