## Ink 執行橋接：把 inkgd 的 InkStory 包成與介面無關的「一步一步」API。
##
## 用法（介面或測試）：
##   var bridge = InkBridge.new()
##   bridge.load_story_file("res://ink/build/main.json")
##   bridge.attach_state(game_state)          # 需有 get_value / apply_effects / check_conditions
##   bridge.start("act1_ch06", {"disciple_name": "燕歸"})
##   while true:
##       var step = bridge.next_step()
##       match step.type:
##           "screen":  顯示 step.lines（已依「每畫面 ≤3 行／約 60 字」切好）
##           "choices": 顯示 step.choices，玩家選後 bridge.choose(index)
##           "fight":   交給過招模組，結束後 bridge.submit_fight_result(result)
##           "end":     結束
##
## 標籤約定（見 docs/dev/story.md）：
##   # fx:add <key> <value> / # fx:set <key> <value>   效果，立即交給 GameState
##   # fight:<enemy_id>                                 過招請求；結果寫入 Ink 變數 fight_won
##   # speaker:<id>                                     說話者（介面用來顯示名牌）
##   # break                                            強制換新畫面
extends RefCounted

const RUNTIME_NODE_NAME := "__InkRuntime"
const FX_PREFIX := "fx:"
const FIGHT_PREFIX := "fight:"
const SPEAKER_PREFIX := "speaker:"
const BREAK_TAG := "break"
const FIGHT_WON_VAR := "fight_won"
const VAR_SEPARATOR := "__"
## 句末標點：過長的一行在這些字元之後切開。
const SENTENCE_ENDS := ["。", "！", "？", "…", "；", "」", "』"]

## 寫作規範（00_開發計畫）：單一畫面不超過 3 行，直式手機一行約 20 字（約 60 字）。
var max_lines_per_screen := 3
var chars_per_line := 20

## 已套用的所有效果（本次 start() 以來）。
var applied_effects: Array = []
## inkgd 回報的錯誤與本橋接的解析錯誤。
var errors: Array = []

static var _runtime: Node = null

var _story = null
var _state = null
var _knot := ""
var _running := false
var _queue: Array = []
var _pending_lines: Array = []
var _orphan_effects: Array = []
var _awaiting_fight: Dictionary = {}
var _awaiting_choice := false


# --------------------------------------------------------------------------- #
# 載入與設定
# --------------------------------------------------------------------------- #

## inkgd 需要場景樹根節點下有一個名為 __InkRuntime 的節點。
## 直接建立節點而不呼叫 InkRuntimeManager.init()，避免它先 get_node() 造成的錯誤訊息。
## 遊戲中請在主場景 _ready 之後（或 call_deferred）呼叫一次。
static func ensure_runtime() -> Node:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		return null
	if tree.root.has_node(RUNTIME_NODE_NAME):
		_runtime = tree.root.get_node(RUNTIME_NODE_NAME)
		return _runtime
	var rt: Node = load("res://addons/inkgd/ink_runtime.gd").new()
	# 不用 assert 中斷：錯誤改由 errors 收集，避免 debug 版直接停住。
	rt.stop_execution_on_exception = false
	rt.stop_execution_on_error = false
	tree.root.add_child(rt)
	_runtime = rt
	return rt


func load_story_file(path: String) -> bool:
	if not FileAccess.file_exists(path):
		errors.append("story file not found: " + path)
		return false
	return load_story_json(FileAccess.get_file_as_string(path))


func load_story_json(json_text: String) -> bool:
	var rt := ensure_runtime()
	if rt == null:
		errors.append("no SceneTree: cannot create InkRuntime")
		return false
	if json_text.begins_with(char(0xFEFF)):
		json_text = json_text.substr(1)
	_story = load("res://addons/inkgd/runtime/ink_story.gd").new(json_text, rt)
	return _story != null


## state 為 GameState 或測試替身：get_value(key)、apply_effects(effects)、check_conditions(conds)。
func attach_state(state) -> void:
	_state = state


func has_story() -> bool:
	return _story != null


func has_knot(knot: String) -> bool:
	if _story == null or knot == "":
		return false
	return _story.knot_container_with_name(knot.split(".")[0]) != null


func has_variable(var_name: String) -> bool:
	return _story != null and _story.variables_state.global_variable_exists_with_name(var_name)


func get_variable(var_name: String):
	if not has_variable(var_name):
		return null
	return _story.variables_state.get_variable(var_name)


func set_variable(var_name: String, value) -> bool:
	if not has_variable(var_name):
		return false
	_story.variables_state.set_variable(var_name, to_ink_value(value))
	return true


# --------------------------------------------------------------------------- #
# 執行
# --------------------------------------------------------------------------- #

## 從頭執行一個 knot（或 knot.stitch）。每次都重設 Ink 狀態，再把遊戲狀態同步進 Ink 變數：
## 需要跨事件保存的東西一律以 fx 標籤寫回 GameState，Ink 本身不保存。
func start(knot: String, extra_vars: Dictionary = {}) -> bool:
	if not has_knot(knot):
		errors.append("unknown knot: " + knot)
		_running = false
		return false
	_story.reset_state()
	_story.reset_errors()
	_knot = knot
	_queue.clear()
	_pending_lines.clear()
	_orphan_effects.clear()
	_awaiting_fight = {}
	_awaiting_choice = false
	applied_effects = []
	sync_state_to_ink()
	set_variable(FIGHT_WON_VAR, false)
	for k in extra_vars:
		set_variable(str(k), extra_vars[k])
	_story.choose_path_string(knot)
	_running = true
	return true


## 把所有「名稱含 __ 的 Ink 全域變數」設成對應遊戲狀態鍵的值（attr__agility ← attr.agility）。
func sync_state_to_ink() -> void:
	if _story == null or _state == null:
		return
	for var_name in _story.variables_state.enumerate():
		if VAR_SEPARATOR in var_name:
			var v = _state.get_value(var_to_key(var_name))
			if v != null:
				_story.variables_state.set_variable(var_name, to_ink_value(v))


func is_running() -> bool:
	return _running or not _queue.is_empty()


func current_knot() -> String:
	return _knot


## 取下一步。型別：
##   {"type":"screen", "lines":[String], "speaker":String, "effects":[effect]}
##   {"type":"choices", "choices":[{"index":int, "text":String, "tags":[String]}]}
##   {"type":"fight", "enemy_id":String, "context":{"knot":String}}
##   {"type":"end", "knot":String, "effects":[本次所有效果]}
func next_step() -> Dictionary:
	if _queue.is_empty() and _running and _awaiting_fight.is_empty() and not _awaiting_choice:
		_pump()
	if not _queue.is_empty():
		return _queue.pop_front()
	if not _awaiting_fight.is_empty():
		return _awaiting_fight.duplicate(true)
	if _awaiting_choice:
		return _choices_step()
	return {"type": "end", "knot": _knot, "effects": applied_effects.duplicate(true)}


func choose(index: int) -> bool:
	if not _awaiting_choice or index < 0 or index >= _story.current_choices.size():
		errors.append("invalid choice index %d" % index)
		return false
	_awaiting_choice = false
	_story.choose_choice_index(index)
	return true


## 過招結果：至少含 won: bool、effects: Array。effects 由這裡交給 GameState。
func submit_fight_result(result: Dictionary) -> bool:
	if _awaiting_fight.is_empty():
		errors.append("submit_fight_result without pending fight")
		return false
	_awaiting_fight = {}
	var effects: Array = result.get("effects", [])
	_apply_effects(effects)
	_orphan_effects.append_array(effects)
	set_variable(FIGHT_WON_VAR, bool(result.get("won", false)))
	return true


## 無介面時一次跑完（測試、模擬工具用）。
## choice_picker(choices: Array) -> int；fight_resolver(enemy_id, context) -> Dictionary。
func run_auto(choice_picker: Callable, fight_resolver: Callable = Callable(), max_steps := 2000) -> Dictionary:
	var out := {"screens": [], "choices": [], "fights": [], "effects": [], "ended": false}
	for _i in max_steps:
		var step := next_step()
		match step["type"]:
			"screen":
				out["screens"].append(step)
			"choices":
				var idx: int = choice_picker.call(step["choices"])
				out["choices"].append({"offered": step["choices"], "picked": idx})
				if not choose(idx):
					break
			"fight":
				var result: Dictionary = {"won": true, "effects": []}
				if fight_resolver.is_valid():
					result = fight_resolver.call(step["enemy_id"], step["context"])
				out["fights"].append({"enemy_id": step["enemy_id"], "result": result})
				submit_fight_result(result)
			"end":
				out["ended"] = true
				out["effects"] = step["effects"]
				break
	out["errors"] = errors.duplicate()
	return out


# --------------------------------------------------------------------------- #
# 內部
# --------------------------------------------------------------------------- #

func _pump() -> void:
	while _story.can_continue:
		var text: String = _story.continue_story().strip_edges()
		_collect_story_errors()
		var parsed := parse_tags(_story.current_tags)
		errors.append_array(parsed["errors"])
		if parsed["break"]:
			_flush_screens()
		var effects: Array = parsed["effects"]
		_apply_effects(effects)
		if text != "":
			var line_effects: Array = _orphan_effects + effects
			_orphan_effects = []
			_pending_lines.append({"text": text, "speaker": parsed["speaker"], "effects": line_effects})
		else:
			_orphan_effects.append_array(effects)
		if parsed["fight"] != "":
			_flush_screens()
			_awaiting_fight = {"type": "fight", "enemy_id": parsed["fight"], "context": {"knot": _knot}}
			return
	_flush_screens()
	if _story.current_choices.size() > 0:
		_awaiting_choice = true
		return
	_running = false


func _choices_step() -> Dictionary:
	var list: Array = []
	for c in _story.current_choices:
		list.append({"index": c.index, "text": str(c.text).strip_edges(), "tags": c.tags if c.tags != null else []})
	return {"type": "choices", "choices": list}


func _flush_screens() -> void:
	if _pending_lines.is_empty():
		return
	_queue.append_array(split_screens(_pending_lines, max_lines_per_screen, chars_per_line))
	_pending_lines = []


func _apply_effects(effects: Array) -> void:
	if effects.is_empty():
		return
	applied_effects.append_array(effects)
	if _state != null:
		_state.apply_effects(effects)
	for e in effects:
		var var_name := key_to_var(str(e.get("key", "")))
		if not has_variable(var_name):
			continue
		if _state != null:
			var v = _state.get_value(e["key"])
			if v != null:
				set_variable(var_name, v)
		elif e.get("op") == "set":
			set_variable(var_name, e.get("value"))
		elif e.get("op") == "add":
			var cur = get_variable(var_name)
			set_variable(var_name, (cur if cur is int or cur is float else 0) + e.get("value", 0))


func _collect_story_errors() -> void:
	if _story.has_error:
		for err in _story.current_errors:
			errors.append(str(err))
		_story.reset_errors()


# --------------------------------------------------------------------------- #
# 靜態工具（可單獨測試）
# --------------------------------------------------------------------------- #

## "attr.agility" -> "attr__agility"
static func key_to_var(key: String) -> String:
	return key.replace(".", VAR_SEPARATOR)


## "attr__agility" -> "attr.agility"
static func var_to_key(var_name: String) -> String:
	return var_name.replace(VAR_SEPARATOR, ".")


## 遊戲值轉成 Ink 可接受的值：整數值的 float 轉 int，StringName 轉 String。
static func to_ink_value(v):
	if v is float and is_equal_approx(v, roundf(v)) and absf(v) < 1e15:
		return int(roundf(v))
	if v is StringName:
		return str(v)
	return v


## 解析單一標籤 "fx:add attr.charm 1" -> {"op":"add","key":"attr.charm","value":1}。
## 不是 fx 標籤時回傳 {}；格式錯誤時回傳 {"error": 訊息}。
static func parse_fx_tag(tag: String) -> Dictionary:
	tag = tag.strip_edges()
	if not tag.begins_with(FX_PREFIX):
		return {}
	var parts := tag.substr(FX_PREFIX.length()).strip_edges().split(" ", false)
	if parts.size() != 3:
		return {"error": "fx tag needs 'op key value': " + tag}
	var op := parts[0]
	if op != "add" and op != "set":
		return {"error": "fx op must be add or set: " + tag}
	var value = parse_value(parts[2])
	if op == "add" and not (value is int or value is float):
		return {"error": "fx add needs a number: " + tag}
	return {"op": op, "key": parts[1], "value": value}


## "3" -> 3、"-1.5" -> -1.5、"true" -> true、其他 -> 字串（可加引號）。
static func parse_value(s: String):
	s = s.strip_edges()
	if s == "true":
		return true
	if s == "false":
		return false
	if s.is_valid_int():
		return s.to_int()
	if s.is_valid_float():
		return s.to_float()
	if s.length() >= 2 and s.begins_with("\"") and s.ends_with("\""):
		return s.substr(1, s.length() - 2)
	return s


## 解析一行的所有標籤。
static func parse_tags(tags) -> Dictionary:
	var out := {"effects": [], "fight": "", "speaker": "", "break": false, "other": [], "errors": []}
	if tags == null:
		return out
	for raw in tags:
		var tag := str(raw).strip_edges()
		if tag.begins_with(FX_PREFIX):
			var fx := parse_fx_tag(tag)
			if fx.has("error"):
				out["errors"].append(fx["error"])
			else:
				out["effects"].append(fx)
		elif tag.begins_with(FIGHT_PREFIX):
			out["fight"] = tag.substr(FIGHT_PREFIX.length()).strip_edges()
		elif tag.begins_with(SPEAKER_PREFIX):
			out["speaker"] = tag.substr(SPEAKER_PREFIX.length()).strip_edges()
		elif tag == BREAK_TAG:
			out["break"] = true
		elif tag != "":
			out["other"].append(tag)
	return out


## 一行文字在畫面上佔幾行。
static func display_lines(text: String, per_line: int) -> int:
	return maxi(1, ceili(float(text.length()) / float(per_line)))


## 把超過一個畫面的長行依句末標點切段；單句仍太長時硬切。
static func split_long_text(text: String, max_chars: int) -> Array:
	if text.length() <= max_chars:
		return [text]
	var sentences: Array = []
	var cur := ""
	for ch in text:
		cur += ch
		if ch in SENTENCE_ENDS:
			sentences.append(cur)
			cur = ""
	if cur != "":
		sentences.append(cur)
	var chunks: Array = []
	var chunk := ""
	for s in sentences:
		while s.length() > max_chars:
			if chunk != "":
				chunks.append(chunk)
				chunk = ""
			chunks.append(s.substr(0, max_chars))
			s = s.substr(max_chars)
		if chunk.length() + s.length() > max_chars:
			chunks.append(chunk)
			chunk = ""
		chunk += s
	if chunk != "":
		chunks.append(chunk)
	return chunks


## lines: [{"text","speaker","effects"}] -> 畫面陣列。
## 規則：每畫面最多 max_lines 行（依每行字數折算）、不混合不同說話者。
static func split_screens(lines: Array, max_lines: int, per_line: int) -> Array:
	var screens: Array = []
	var cur: Dictionary = {}
	var used := 0
	var max_chars := max_lines * per_line
	for line in lines:
		var speaker: String = line.get("speaker", "")
		var pieces := split_long_text(line["text"], max_chars)
		for i in pieces.size():
			var piece: String = pieces[i]
			var need := display_lines(piece, per_line)
			if not cur.is_empty() and (cur["speaker"] != speaker or used + need > max_lines):
				screens.append(cur)
				cur = {}
			if cur.is_empty():
				cur = {"type": "screen", "lines": [], "speaker": speaker, "effects": []}
				used = 0
			cur["lines"].append(piece)
			used += need
			if i == 0:
				cur["effects"].append_array(line.get("effects", []))
	if not cur.is_empty():
		screens.append(cur)
	return screens
