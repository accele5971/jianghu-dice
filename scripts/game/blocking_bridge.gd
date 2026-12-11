## 把 core 的同步 Callable（過招、闖蕩事件、月底闖蕩）接到非同步的介面上。
##
## core 在同步呼叫中等待結果：expedition.choose_path() 內呼叫 resolve_fight(enemy, ctx) 並立刻要回傳值；
## calendar 的 month_ended 訊號也在 schedule.end_week() 內同步發出。介面需要讓玩家逐回合操作，
## 所以把這些同步呼叫放到工作執行緒（run），工作執行緒需要介面時呼叫 ask() 阻塞等待，
## 主執行緒收到 requested 訊號、跑完介面後以 answer() 回覆。兩邊不會同時存取 GameState：
## 工作執行緒在 ask() 等待期間只有主執行緒在動，主執行緒在 run() 期間只等待（await）。
##
##   var r = await bridge.run(func(): return session.end_week())   # 主執行緒
##   bridge.requested.connect(_on_request)                           # req = {kind, payload}
##   bridge.answer(req, value)
extends RefCounted

signal requested(req: Dictionary)
signal _task_done(box: Dictionary)


func run(c: Callable) -> Variant:
	var box := {"done": false, "value": null}
	var t := Thread.new()
	t.start(_worker.bind(c, box))
	while not box["done"]:
		var finished: Dictionary = await _task_done
		if is_same(finished, box):
			break
	t.wait_to_finish()
	return box["value"]


func _worker(c: Callable, box: Dictionary) -> void:
	box["value"] = c.call()
	box["done"] = true
	_emit_done.call_deferred(box)


func _emit_done(box: Dictionary) -> void:
	_task_done.emit(box)


## 在工作執行緒中呼叫：交給主執行緒處理並阻塞等待結果。
func ask(kind: String, payload: Dictionary) -> Variant:
	if OS.get_thread_caller_id() == OS.get_main_thread_id():
		push_error("BlockingBridge.ask() 必須在 run() 的工作執行緒中呼叫：" + kind)
		return null
	var req := {"kind": kind, "payload": payload, "sem": Semaphore.new(), "answer": null}
	_emit_request.call_deferred(req)
	req["sem"].wait()
	return req["answer"]


func _emit_request(req: Dictionary) -> void:
	requested.emit(req)


func answer(req: Dictionary, value: Variant) -> void:
	req["answer"] = value
	req["sem"].post()
