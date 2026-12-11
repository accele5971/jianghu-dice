## 標題畫面：新遊戲／繼續／招式特寫設定。done 回傳 "new" 或 "continue"。
## 背景 assets/bg/title.png（180×320，滿版）；缺檔時退回「標題字＋客棧外景（冬夜）」，外景也缺時用程式繪製的暫代圖。
extends "res://scripts/ui/screens/screen_base.gd"

const HubScene = preload("res://scripts/ui/widgets/hub_scene.gd")
const Art = preload("res://scripts/ui/art.gd")
const Settings = preload("res://scripts/ui/settings.gd")
const BgView = preload("res://scripts/ui/widgets/bg_view.gd")

var has_title_art := false


func build() -> void:
	var bg = BgView.make("title.png")
	has_title_art = bg.has_art()
	body.add_theme_constant_override("separation", 4)
	if has_title_art:
		add_child(bg)
		move_child(bg, 1)
		# 標題圖不含標題字：右上掛一面直書匾額（墨底金字，16 px 標題字）
		var plaque := UI.panel("PanelDark")
		var col := UI.vbox(0)
		plaque.add_child(col)
		for ch in "江湖客棧記":
			var l := UI.label(ch, "LabelHeader")
			l.add_theme_color_override("font_color", UI.C("gamboge4"))
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			col.add_child(l)
		add_child(plaque)
		plaque.reset_size()
		plaque.position = Vector2(UI.W - 10 - plaque.get_combined_minimum_size().x, 12)
		var sub := UI.vbox(0)
		for ch in "風沙渡歸雁客棧":
			var l := UI.label(ch, "LabelLight")
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			sub.add_child(l)
		add_child(sub)
		sub.reset_size()
		sub.position = Vector2(plaque.position.x - 4 - sub.get_combined_minimum_size().x, 16)
		body.add_child(UI.spacer())
		body.add_theme_constant_override("separation", 3)
	else:
		bg.free()
		body.add_child(UI.spacer(false))
		var t := UI.label("江湖客棧記", "LabelTitle")
		t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		body.add_child(t)
		var sub := UI.label("風沙渡・歸雁客棧", "LabelMuted")
		sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		body.add_child(sub)
		var holder := Control.new()
		holder.custom_minimum_size = Vector2(UI.W - 4, HubScene.H)
		body.add_child(holder)
		var view = HubScene.new()
		view.position = Vector2(-2, 0)  # 滿版（版面有 2 px 外距）
		holder.add_child(view)
		view.setup(_title_session(), true)
		body.add_child(UI.spacer())
	# 有標題圖時，按鈕全部放在 manifest 的 menu_safe 區（畫面底部 58 px）內
	var bh := 18 if has_title_art else 20
	var nb := UI.button("新的江湖", func(): emit_done("new"), "ButtonMain")
	nb.custom_minimum_size = Vector2(0, bh)
	body.add_child(nb)
	var cb := UI.button("繼續", func(): emit_done("continue"))
	cb.custom_minimum_size = Vector2(0, bh)
	cb.disabled = not args.get("has_save", false)
	body.add_child(cb)
	var sb := UI.button(_cutin_text(), _cycle_cutin, "ButtonWood")
	sb.custom_minimum_size = Vector2(0, 18)
	body.add_child(sb)
	if not has_title_art:
		var foot := UI.label("v0.1 垂直切片", "LabelMuted")
		foot.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		body.add_child(foot)


func _cutin_text() -> String:
	return "招式特寫：%s" % Settings.CUTIN_NAMES.get(Settings.cutin_mode(), "")


func _cycle_cutin() -> void:
	Settings.next_cutin_mode()
	rebuild()


## 標題畫面還沒有遊戲進度：外景用冬季（序章的雪夜）。
func _title_session():
	return null
