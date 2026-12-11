## 招式 Cut-in 的觸發判定（03_武學系統「招式 Cut-in 演出」）。純函式，不碰畫面，供測試直接呼叫。
##
## 完整 cut-in（約 1.0 秒；圓滿 1.2 秒）：
##   玩家出「變招」（招式資料 variant = true，大成後第 4 招）
##   玩家某門武學練到圓滿（tier_index = 3）後的首次實戰使用（每份存檔每門武學一次，加「圓滿」朱印）
##   頭目出絕招（招式資料 signature = true；資料沒有這個欄位時，以頭目招式中威力最高的一招代替）
##   頭目氣血過半換招（Combat.boss_shifted 由 false 變 true 的那一回合之後）
## 短演出：玩家或對手克制成功（relation counter / countered）→ 閃光＋「剋」字朱印，約 0.4 秒；
##         決勝一擊（ko）或點到為止 → 定格＋劍光殘影，約 0.5 秒。
## 設定（Settings.cutin_mode）只管完整 cut-in：all 全部、first 每場只播第一次、off 不播；短演出一律播放。
extends RefCounted

const FULL_SEC := 1.0
const YUANMAN_SEC := 1.2
const YUANMAN_TIER := 3


## 頭目的絕招 id（沒有頭目或沒有招式時回傳 ""）。
static func signature_move(fighter: Dictionary, arts) -> String:
	if not fighter.get("boss", false):
		return ""
	var best := ""
	var best_power := -1.0
	for mid in fighter.get("moves", []):
		var m: Dictionary = arts.get_move(str(mid))
		if m.get("signature", false):
			return str(mid)
		if float(m.get("power", 0)) > best_power:
			best_power = float(m.get("power", 0))
			best = str(mid)
	return best


static func art_of(move_id: String) -> String:
	var parts := move_id.split(".", true, 1)
	return parts[0] if parts.size() == 2 and parts[0] != "foe" else ""


## 依一回合的結算決定要播的演出。
##   combat：已 resolve_round 的 Combat；action：玩家送出的動作；summary：resolve_round 的回傳；
##   shifted_before：結算前的 combat.boss_shifted；yuanman_seen：已播過圓滿 cut-in 的武學 id（會被加入新的）；
##   mode：all / first / off；played：本場已播過幾次完整 cut-in。
## 回傳 {"pre": [spec], "post": [spec], "short": [effect], "yuanman_new": [art_id]}
##   spec：{side: "a"|"b", kind: variant|yuanman|signature|shift, name, cls, yuanman: bool, sec}
##   effect：{type: "counter", side} 或 {type: "finish", side, outcome}
static func decide(combat, arts, action: Dictionary, summary: Dictionary, shifted_before: bool,
		yuanman_seen: Array, mode := "first", played := 0) -> Dictionary:
	var out := {"pre": [], "post": [], "short": [], "yuanman_new": []}
	if summary.is_empty():
		return out
	var actions: Dictionary = summary.get("actions", {})
	var classes: Dictionary = summary.get("classes", {})
	var candidates: Array = []
	# 玩家：變招／圓滿首次
	var a_move := str(actions.get("a", {}).get("move", action.get("move", "")))
	if a_move != "" and not actions.get("a", {}).get("guard", false):
		var m: Dictionary = arts.get_move(a_move)
		var art_id := art_of(a_move)
		var xp := float(combat.fighter("a").get("art_xp", {}).get(art_id, 0.0)) if art_id != "" else 0.0
		var yuanman: bool = art_id != "" and arts.tier_index(xp) >= YUANMAN_TIER and not (art_id in yuanman_seen)
		if yuanman:
			yuanman_seen.append(art_id)
			out["yuanman_new"].append(art_id)
		if m.get("variant", false) or yuanman:
			candidates.append({"side": "a", "kind": "yuanman" if yuanman else "variant", "name": str(m.get("name", "")),
				"cls": str(classes.get("a", m.get("class", ""))), "yuanman": yuanman, "sec": YUANMAN_SEC if yuanman else FULL_SEC})
	# 頭目絕招
	var b: Dictionary = combat.fighter("b")
	var b_move := str(actions.get("b", {}).get("move", ""))
	if b_move != "" and b_move == signature_move(b, arts):
		var bm: Dictionary = arts.get_move(b_move)
		candidates.append({"side": "b", "kind": "signature", "name": str(bm.get("name", "")),
			"cls": str(classes.get("b", bm.get("class", ""))), "yuanman": false, "sec": FULL_SEC})
	# 先手的一方先播
	if summary.get("first", "a") == "b":
		candidates.sort_custom(func(x, y): return x["side"] == "b" and y["side"] == "a")
	var post: Array = []
	if combat.boss_shifted and not shifted_before and not combat.is_over():
		post.append({"side": "b", "kind": "shift", "name": "換招", "cls": str(b.get("prefer", "")), "yuanman": false, "sec": FULL_SEC})
	# 依設定篩選
	for spec in candidates:
		if _allowed(mode, played):
			out["pre"].append(spec)
			played += 1
	for spec in post:
		if _allowed(mode, played):
			out["post"].append(spec)
			played += 1
	# 短演出
	var rel := str(summary.get("relation", ""))
	if rel == "counter":
		out["short"].append({"type": "counter", "side": "a"})
	elif rel == "countered":
		out["short"].append({"type": "counter", "side": "b"})
	if combat.is_over():
		var r: Dictionary = combat.get_result()
		if r.get("outcome", "") in ["ko", "spared"]:
			out["short"].append({"type": "finish", "side": str(r.get("winner", "a")), "outcome": str(r.get("outcome", ""))})
	return out


static func _allowed(mode: String, played: int) -> bool:
	match mode:
		"off":
			return false
		"all":
			return true
	return played == 0
