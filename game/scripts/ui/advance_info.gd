class_name AdvanceInfo
extends RefCounted
## 전직 갈래 설명 줄 (로비 전직 카드·체험판 갈래 고르기가 같이 씀):
## 문장 + 이름 · 역할·거리 · 주 능력치 · 갈래 보정 · 바뀌는 스킬 목록


## v에 설명 줄을 붙임. name_size = 이름 글자 크기
static func add_lines(v: VBoxContainer, row: Dictionary, name_size: int = 10) -> void:
	var adv_id: String = String(row["id"])
	var head: HBoxContainer = UiKit.hbox(3)
	head.add_child(BranchEmblem.make(adv_id, float(name_size) + 2.0))
	var name_l: Label = UiKit.label(TranslationServer.translate("ADV_" + adv_id.to_upper()), name_size, Color(0.75, 0.9, 1.0))
	name_l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(name_l)
	v.add_child(head)
	var range_txt: String = TranslationServer.translate("BAND_" + String(row["band"]).to_upper())
	if String(row.get("range", "")) != "":
		range_txt += " %s" % String(row["range"])
	v.add_child(UiKit.label(TranslationServer.translate("CLASS_ROLE_LINE") % [range_txt, TranslationServer.translate("ADV_ROLE_" + adv_id.to_upper())], 7))
	var mains: PackedStringArray = []
	for s: String in String(row["main_stats"]).split("|"):
		mains.append(TranslationServer.translate("STAT_" + s.to_upper()))
	v.add_child(UiKit.label(TranslationServer.translate("ADV_MAIN_STATS") % " · ".join(mains), 7, UiKit.FOCUS))
	var bonuses: PackedStringArray = []
	var bonus: Dictionary = Combat.advance_bonus(row)
	for k: String in bonus:
		var val: float = float(bonus[k])
		var vs: String = "×%.1f" % val if k == "part_break_mult" else ("%+d%%" % roundi(val * 100.0))
		bonuses.append(TranslationServer.translate("ADV_BONUS_" + k.to_upper()) % vs)
	v.add_child(UiKit.label(", ".join(bonuses), 7, Color(0.6, 1, 0.7)))
	v.add_child(UiKit.label(TranslationServer.translate("ADV_SKILLS"), 7, UiKit.DIM))
	for s: Dictionary in DataDB.get_advance_skills(adv_id):
		var slot: String = String(s["slot"])
		var line: String = TranslationServer.translate("SKILL_" + String(s["id"]).to_upper())
		if slot == "passive_adv":
			line = TranslationServer.translate("ADV_SLOT_PASSIVE") % [line, TranslationServer.translate("ADV_PASSIVE_DESC_" + adv_id.to_upper())]
		else:
			if String(s.get("coef", "")) != "":
				var hits: int = int(s["hits"]) if String(s.get("hits", "")) != "" else 1
				line += "  %s%%" % String(s["coef"]) + (" ×%d" % hits if hits > 1 else "")
			line = TranslationServer.translate("ADV_SLOT_" + slot.to_upper()) + " " + line
		v.add_child(UiKit.label(line, 7))
