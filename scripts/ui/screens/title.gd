## 標題畫面：新遊戲／繼續。done 回傳 "new" 或 "continue"。
extends "res://scripts/ui/screens/screen_base.gd"

const InnView = preload("res://scripts/ui/widgets/inn_view.gd")


func build() -> void:
	body.add_theme_constant_override("separation", 6)
	body.add_child(UI.spacer(false))
	var t := UI.label("江湖客棧記", "LabelTitle")
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.add_child(t)
	var sub := UI.label("風沙渡・歸雁客棧", "LabelMuted")
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.add_child(sub)
	var view = InnView.new()
	view.custom_minimum_size = Vector2(0, 110)
	body.add_child(view)
	body.add_child(UI.spacer())
	var nb := UI.button("新的江湖", func(): emit_done("new"), "ButtonMain")
	nb.custom_minimum_size = Vector2(0, 20)
	body.add_child(nb)
	var cb := UI.button("繼續", func(): emit_done("continue"))
	cb.custom_minimum_size = Vector2(0, 20)
	cb.disabled = not args.get("has_save", false)
	body.add_child(cb)
	var foot := UI.label("v0.1 垂直切片", "LabelMuted")
	foot.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.add_child(foot)
