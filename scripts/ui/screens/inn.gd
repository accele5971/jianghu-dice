## 客棧經營：規模、名聲、設施、夥計、店規與上月帳本。
## args.ledger = true 時為「月底結算」模式（只顯示帳本，按鈕為「繼續」）。
extends "res://scripts/ui/screens/screen_base.gd"

const Art = preload("res://scripts/ui/art.gd")
const HubScreen = preload("res://scripts/ui/screens/hub.gd")
const BgView = preload("res://scripts/ui/widgets/bg_view.gd")

const UPGRADE_REASON := {"max_level": "已是最高規模", "fame": "名聲不足", "year": "年份未到", "debt": "尚有賒帳", "silver": "銀兩不足"}
const BUILD_REASON := {"built": "已建", "level": "規模不足", "slots": "沒有空位", "silver": "銀兩不足", "unknown": "?"}
const FACILITY_DESC := {"kitchen": "客單價+1・掌勺", "cellar": "客單價+1・冬季客流", "stable": "夏季客流・路費減半",
	"training_ground": "對練", "storyteller_stage": "名聲每月+1", "pharmacy": "藥房收入・抓藥",
	"study_room": "讀書悟性×1.5", "secret_cellar": "收留被追捕的人"}


func build() -> void:
	var st = session.state
	var inn = session.inn
	var ledger_mode: bool = args.get("ledger", false)
	header("月底結算" if ledger_mode else "客棧經營", not ledger_mode)
	var lv: Dictionary = inn.current_level_info(st)
	var root: VBoxContainer = body if ledger_mode else scroll_list()
	# 客棧內景（180×140 裁中央 176×96；帳本在夜裡結，用夜景）。不縮放。
	var interior = BgView.make("inn_interior_%s.png" % ("night" if ledger_mode or HubScreen.is_night(session.week()) else "day"),
		UI.W - 4, 96)
	if interior.has_art():
		root.add_child(interior)
	else:
		interior.free()
	var p := UI.panel("PanelWood")
	root.add_child(p)
	var v := UI.vbox(1)
	p.add_child(v)
	v.add_child(UI.label("規模%d　%s" % [int(st.get_value("inn.level")), lv.get("name", "")]))
	var money := UI.hbox(4)
	v.add_child(money)
	money.add_child(UI.label("名聲%d" % int(st.get_value("inn.fame"))))
	money.add_child(UI.icon_label("silver", "%d兩" % int(st.get_value("res.silver")), "LabelGold"))
	money.add_child(UI.label("賒帳%d" % int(st.get_value("inn.debt"))))
	var pol: Dictionary = inn.data["policies"].get(st.inn["policy"], {})
	v.add_child(UI.label("店規：%s" % pol.get("name", "")))
	var guests: Array = []
	for g in st.inn["guests"]:
		guests.append(inn.data["guests"]["types"].get(g, {}).get("name", g))
	var gl := UI.label("住客：" + ("、".join(guests) if not guests.is_empty() else "冷清"), "", true)
	v.add_child(gl)
	if int(st.get_value("inn.damage")) > 0:
		v.add_child(UI.label("受損%d級（修繕%d兩）" % [int(st.get_value("inn.damage")), inn.repair_cost(st)], "LabelAccent"))

	# 帳本
	var led := UI.panel("PanelWood")
	root.add_child(led)
	var lv2 := UI.vbox(1)
	led.add_child(lv2)
	var s: Dictionary = args.get("settlement", session.last_settlement)
	if s.is_empty():
		var rev: Dictionary = inn.revenue(st)
		var ex: Dictionary = inn.expenses(st)
		lv2.add_child(UI.label("本月預估", "LabelMuted"))
		lv2.add_child(UI.label("客流%d人次　客單價%d" % [int(rev["guests"]), int(rev["price"])]))
		lv2.add_child(UI.label("營收%d　開支%d" % [int(rev["total"]), int(ex["total"])]))
	else:
		lv2.add_child(UI.label("第%d月帳本" % int(s.get("month", 0)), "LabelMuted"))
		lv2.add_child(UI.label("客流%d人次　客單價%d" % [int(round(float(s.get("guests", 0)))), int(s.get("price", 0))]))
		lv2.add_child(UI.label("營收%d　開支%d" % [int(s.get("revenue", 0)), int(s.get("expenses", 0))]))
		var net := int(s.get("net", 0))
		var nl := UI.label("結餘%+d　名聲%+d" % [net, int(s.get("fame_delta", 0))], "LabelAccent" if net < 0 else "")
		lv2.add_child(nl)
		lv2.add_child(UI.label(_ledger_line(s), "LabelMuted", true))

	if ledger_mode:
		body.add_child(UI.spacer())
		var c := UI.button("繼續", func(): emit_done("continue"), "ButtonMain")
		c.custom_minimum_size = Vector2(0, 20)
		body.add_child(c)
		return

	# 升級
	var why: String = inn.can_upgrade(st)
	var nxt_level := int(st.get_value("inn.level")) + 1
	var up_text := "已是最高規模"
	if nxt_level <= inn.data["levels"].size():
		var nx: Dictionary = inn.level_info(nxt_level)
		up_text = "升級：%s\n%d兩・名聲%d" % [nx["name"], int(nx["cost"]), int(nx["fame_req"])]
		if why != "":
			up_text += "　" + UPGRADE_REASON.get(why, why)
	var ub := UI.button(up_text, _upgrade, "ButtonCard")
	ub.alignment = HORIZONTAL_ALIGNMENT_LEFT
	ub.disabled = why != ""
	root.add_child(ub)

	# 夥計
	var sh := UI.hbox()
	root.add_child(sh)
	var sl := UI.label("夥計%d/%d・薪%d" % [int(st.inn["staff"]), inn.max_staff(st), int(inn.data["staff"]["wage"])])
	sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sh.add_child(sl)
	var hire := UI.button("雇", func(): inn.hire_staff(st); rebuild(), "ButtonWood")
	hire.disabled = int(st.inn["staff"]) >= inn.max_staff(st)
	sh.add_child(hire)
	var fire := UI.button("辭", func(): inn.dismiss_staff(st); rebuild(), "ButtonWood")
	fire.disabled = int(st.inn["staff"]) <= 0
	sh.add_child(fire)

	# 設施
	root.add_child(UI.label("設施（空位%d）" % inn.free_slots(st), "LabelMuted"))
	var list := root
	for id in inn.data["facilities"]:
		var f: Dictionary = inn.data["facilities"][id]
		var row := UI.hbox()
		list.add_child(row)
		var built: bool = id in st.inn["facilities"]
		var l := UI.label("%s%s\n%s" % [f["name"], "（已建）" if built else "　%d兩" % int(f["cost"]), FACILITY_DESC.get(id, "")],
			"" if built else "LabelMuted")
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(l)
		if built:
			row.add_child(UI.button("拆", func(): inn.demolish(st, id); rebuild(), "ButtonWood"))
		else:
			var reason: String = inn.can_build(st, id)
			var bb := UI.button("建" if reason == "" else BUILD_REASON.get(reason, reason), func(): inn.build(st, id); rebuild(), "ButtonWood")
			bb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			bb.disabled = reason != ""
			row.add_child(bb)


func _ledger_line(s: Dictionary) -> String:
	var season := str(s.get("season", ""))
	if int(s.get("debt", 0)) > 0:
		return "銀兩不夠，先記在帳上。"
	match season:
		"winter":
			return "風雪封路，大堂裡只有幾桌熟客。"
		"summer":
			return "商旅旺季，客房天天住滿。"
		"spring":
			return "春風吹過渡口，往來的客人多了。"
	return "秋收時節，鏢車一輛接一輛。"


func _upgrade() -> void:
	session.inn.upgrade(session.state)
	rebuild()
