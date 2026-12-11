## 曆法：36 個月 × 每月 4 週；一年依冬、春、夏、秋運行，每季 3 個月。
## 時間本身存在 GameState 的 time.month / time.week，本類別只負責換算與推進。
##
## 推進一週時依序發出訊號（此時 time.* 仍是「剛結束」的那一週）：
##   week_ended → (第 4 週) month_ended → (季末) quarter_ended → (年末) year_ended → (最後一週) game_ended
## 之後才把時間推進到下一週。Godot 依連線順序呼叫處理函式，Schedule 先連線，
## 因此後來連線到 month_ended 的處理（例如闖蕩）會在客棧月結之後、季末考校之前執行。
extends RefCounted

signal week_ended(state, month: int, week: int)
signal month_ended(state, month: int)
signal quarter_ended(state, quarter: int)
signal year_ended(state, year: int)
signal game_ended(state)

## 依 ARCHITECTURE.md 的公式；結構性常數（非平衡數值）。
const SEASONS := ["winter", "spring", "summer", "autumn"]
const SEASON_NAMES := {"winter": "冬", "spring": "春", "summer": "夏", "autumn": "秋"}
const MONTHS := 36
const WEEKS_PER_MONTH := 4
const MONTHS_PER_QUARTER := 3
const MONTHS_PER_YEAR := 12


static func season_of(month: int) -> String:
	return SEASONS[((month - 1) % MONTHS_PER_YEAR) / MONTHS_PER_QUARTER]


static func year_of(month: int) -> int:
	return (month - 1) / MONTHS_PER_YEAR + 1


## 第幾季（1–12），第 1 季 = 第一年冬季（第 1–3 月）。
static func quarter_of(month: int) -> int:
	return (month - 1) / MONTHS_PER_QUARTER + 1


static func is_quarter_end(month: int) -> bool:
	return month % MONTHS_PER_QUARTER == 0


static func is_year_end(month: int) -> bool:
	return month % MONTHS_PER_YEAR == 0


## 從開局起算的週序（1 起算），事件冷卻用。
static func absolute_week(month: int, week: int) -> int:
	return (month - 1) * WEEKS_PER_MONTH + week


## 推進一週並發出對應訊號。回傳這次跨過了哪些邊界。
func advance_week(state) -> Dictionary:
	var m: int = state.get_value("time.month")
	var w: int = state.get_value("time.week")
	var report := {
		"month": m, "week": w,
		"month_ended": false, "quarter_ended": false, "year_ended": false, "game_ended": false,
	}
	week_ended.emit(state, m, w)
	if w >= WEEKS_PER_MONTH:
		report["month_ended"] = true
		month_ended.emit(state, m)
		if is_quarter_end(m):
			report["quarter_ended"] = true
			quarter_ended.emit(state, quarter_of(m))
		if is_year_end(m):
			report["year_ended"] = true
			year_ended.emit(state, year_of(m))
		if m >= MONTHS:
			report["game_ended"] = true
			state.game_over = true
			game_ended.emit(state)
			return report
		state.set_value("time.month", m + 1)
		state.set_value("time.week", 1)
	else:
		state.set_value("time.week", w + 1)
	return report
