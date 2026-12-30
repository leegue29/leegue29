extends Node
## 소모품 점검 (2026-12-08): 데이터·번역, 강화석 확률 강화(성공·실패·하락·하락 방지·축복·상한·무기만),
## 장인의 망치·성장의 두루마리·합성 결정, 사냥 아이템(다음 층 한 번), 사냥 드롭, 상점 아이템 칸, 저장 검사·저장/불러오기,
## 실제 층(분노·철벽·불사조·보물 지도·드롭·황금 부적·지혜의 부적), 로비 가방 탭·무기 강화·상점 버튼.
## 실제 저장은 건드리지 않음 (user://test_saves/).

var _fails: int = 0


func _ok(cond: bool, text: String) -> void:
	print("[ConsumablesCheck] %s %s" % ["OK  " if cond else "FAIL", text])
	if not cond:
		_fails += 1


func _ready() -> void:
	SaveManager.use_dir("user://test_saves/")
	GameState.new_profile(GameState.Difficulty.NORMAL, "fighter")
	GameState.profile["flags"].erase("starter_pack")
	_check_data()
	_check_enhance()
	_check_growth()
	_check_hunt()
	_check_drops()
	_check_shop()
	_check_save()
	await _check_stage()
	await _check_lobby()
	GameState.profile = {}
	GameState.in_battle = false
	print("[ConsumablesCheck] 결과: 실패 %d개" % _fails)
	get_tree().quit(1 if _fails > 0 else 0)


func _reset_counts() -> void:
	GameState.profile["materials"] = {Advance.OBLIVION_WATER: 0}
	GameState.profile["buffs"] = []


# ---------------------------------------------------------------- 데이터·번역

func _check_data() -> void:
	var ids: Array[String] = Consumables.ids()
	_ok(ids.size() >= 13, "소모품 %d종" % ids.size())
	for cat: String in ["enhance", "growth", "hunt", "claw"]:
		_ok(not Consumables.ids_of(cat).is_empty(), "분류 %s: %s" % [cat, str(Consumables.ids_of(cat))])
	var bad: Array = []
	for id: String in ids:
		var r: Dictionary = Consumables.row(id)
		if int(r["price"]) <= 0 or float(r["value"]) <= 0.0 or not (Consumables.category(id) in ["enhance", "growth", "hunt", "claw"]):
			bad.append(id)
	_ok(bad.is_empty(), "가격·효과 값·분류가 모두 있음 %s" % str(bad))
	var no_icon: Array = []
	for id: String in ids:
		var tex: Texture2D = Consumables.icon_texture(id)
		if tex == null or tex.get_width() < 40 or tex.get_width() != tex.get_height():
			no_icon.append(id)
	_ok(no_icon.is_empty(), "아이콘 13종 모두 있음 (정사각형, 40px 이상) %s" % str(no_icon))
	var missing: Array = []
	for loc: String in ["ko", "en", "zh_CN"]:
		TranslationServer.set_locale(loc)
		for id: String in ids:
			for key: String in ["ITEM_" + id.to_upper(), "ITEM_DESC_" + id.to_upper()]:
				if tr(key) == key:
					missing.append("%s:%s" % [loc, key])
			if Consumables.item_desc(id).contains("%d") or Consumables.item_desc(id).contains("%s"):
				missing.append("%s:%s 값 안 들어감" % [loc, id])
		for key: String in ["TAB_ITEMS", "ENH_RATE", "ENH_SUCCESS", "ENH_DROP", "ENH_PROTECTED", "ITEM_DROP", "ITEM_PHOENIX_USED",
				"ITEM_GOLD_BONUS", "ITEM_BUFFS_ON", "SHOP_ITEMS", "ITEM_HUNT_FULL", "ENH_WEAPON_ONLY"]:
			if tr(key) == key:
				missing.append("%s:%s" % [loc, key])
	TranslationServer.set_locale("ko")
	_ok(missing.is_empty(), "번역 3개 언어 %s" % str(missing.slice(0, 6)))
	# 강화 확률: 높을수록 성공은 내려가고 하락은 올라감, SSS 상한(+10) 전까지 모든 단계에 행
	var ok_curve: bool = true
	for lv: int in 9:
		if Consumables.success_rate(lv + 1) > Consumables.success_rate(lv) or Consumables.drop_rate(lv + 1) < Consumables.drop_rate(lv):
			ok_curve = false
	_ok(ok_curve, "단계가 오를수록 성공↓ 하락↑ (+0 %d%% → +9 %d%%)" % [roundi(Consumables.success_rate(0) * 100), roundi(Consumables.success_rate(9) * 100)])
	_ok(Consumables.drop_rate(0) == 0.0 and Consumables.drop_rate(2) == 0.0 and Consumables.drop_rate(3) > 0.0, "+0~+2는 안 내려감, +3부터 하락 확률")
	_ok(DataDB.get_table("enhance_rates").size() >= Grades.enhance_cap("SSS"), "확률 표가 SSS 상한(+%d)까지" % Grades.enhance_cap("SSS"))
	_ok(is_equal_approx(Consumables.success_rate(5, true), Consumables.success_rate(5) + Consumables.value(Consumables.BLESSED) / 100.0)
			and Consumables.success_rate(0, true) <= 1.0, "축복의 강화석 +%d%%p, 100%%를 넘지 않음" % roundi(Consumables.value(Consumables.BLESSED)))


# ---------------------------------------------------------------- 강화석

func _check_enhance() -> void:
	_reset_counts()
	var w: Dictionary = Collection.add_item("longsword", "S")   # 상한 +8
	var armor: Dictionary = Collection.add_item("plate_armor", "S")
	_ok(Consumables.enhance_reason(w, false, false) == "ENH_NO_STONE", "강화석 없으면 못 함")
	Consumables.add(Consumables.STONE, 50)
	_ok(Consumables.enhance_reason(armor, false, false) == "ENH_WEAPON_ONLY", "방어구는 강화석 못 씀 (무기만)")
	_ok(Consumables.enhance_reason(w, false, true) == "ENH_NO_PROTECT", "하락 방지 부적을 골랐는데 없으면 못 함")
	var r: Dictionary = Consumables.try_enhance(w, false, false, 0.0)
	_ok(r["result"] == "success" and int(w["enh"]) == 1 and Consumables.count(Consumables.STONE) == 49, "성공: +0 → +1, 강화석 1개 씀")
	r = Consumables.try_enhance(w, false, false, 0.99, 0.0)
	_ok(r["result"] == "fail" and int(w["enh"]) == 1, "+1 실패는 안 내려감 (하락 확률 0)")
	w["enh"] = 5
	r = Consumables.try_enhance(w, false, false, 0.99, 0.0)
	_ok(r["result"] == "drop" and int(w["enh"]) == 4, "+5 실패 + 하락 굴림 → +4")
	w["enh"] = 5
	r = Consumables.try_enhance(w, false, false, 0.99, 0.99)
	_ok(r["result"] == "fail" and int(w["enh"]) == 5, "+5 실패해도 하락 굴림을 피하면 그대로")
	Consumables.add(Consumables.PROTECT, 2)
	r = Consumables.try_enhance(w, false, true, 0.99, 0.0)
	_ok(r["result"] == "protected" and int(w["enh"]) == 5 and Consumables.count(Consumables.PROTECT) == 1, "하락 방지 부적: 안 내려가고 부적 1개 사라짐")
	r = Consumables.try_enhance(w, false, true, 0.0)
	_ok(r["result"] == "success" and int(w["enh"]) == 6 and Consumables.count(Consumables.PROTECT) == 1, "성공하면 부적은 그대로")
	r = Consumables.try_enhance(w, false, true, 0.99, 0.99)
	_ok(r["result"] == "fail" and Consumables.count(Consumables.PROTECT) == 1, "하락이 안 일어난 실패도 부적은 그대로")
	var stones: int = Consumables.count(Consumables.STONE)
	Consumables.add(Consumables.BLESSED, 1)
	r = Consumables.try_enhance(w, true, false, 0.0)
	_ok(r["ok"] and Consumables.count(Consumables.BLESSED) == 0 and Consumables.count(Consumables.STONE) == stones, "축복의 강화석은 강화석 대신 쓰임")
	_ok(Consumables.enhance_reason(w, true, false) == "ENH_NO_STONE", "축복의 강화석이 없으면 축복 강화 못 함")
	w["enh"] = Grades.enhance_cap("S")
	_ok(Consumables.enhance_reason(w, false, false) == "ENH_AT_CAP" and not bool(Consumables.try_enhance(w)["ok"]), "등급 상한(+%d)이면 못 함" % Grades.enhance_cap("S"))
	# 강화 경험치: 단계가 바뀌어도 필요량을 넘지 않음
	w["enh"] = 3
	w["enh_exp"] = 9999
	Consumables.try_enhance(w, false, false, 0.99, 0.0)
	_ok(int(w["enh_exp"]) < Collection.enhance_need(w), "강화 경험치가 다음 필요량보다 작게 고쳐짐 (%d < %d)" % [int(w["enh_exp"]), Collection.enhance_need(w)])
	# 실제 무작위: +4에서 2000번 → 성공률이 표와 비슷
	Consumables.add(Consumables.STONE, 2000)
	var wins: int = 0
	for i: int in 2000:
		w["enh"] = 4
		if Consumables.try_enhance(w)["result"] == "success":
			wins += 1
	var want: float = Consumables.success_rate(4)
	_ok(absf(float(wins) / 2000.0 - want) < 0.04, "무작위 성공률 %.3f (표 %.2f)" % [float(wins) / 2000.0, want])
	# 처음부터 상한까지 몇 번 걸리는지 (부적 없이, 강화석만): 무한히 돌지 않음
	var tries_total: int = 0
	for run: int in 50:
		w["enh"] = 0
		var t: int = 0
		while int(w["enh"]) < Grades.enhance_cap("S") and t < 1000:
			Consumables.add(Consumables.STONE, 1)
			Consumables.try_enhance(w)
			t += 1
		tries_total += t
	_ok(tries_total < 50 * 1000, "S 무기 +0 → +8 평균 %.1f번 (강화석만)" % (float(tries_total) / 50.0))
	Collection.remove_item(int(w["uid"]))
	Collection.remove_item(int(armor["uid"]))


# ---------------------------------------------------------------- 성장 아이템

func _check_growth() -> void:
	_reset_counts()
	var armor: Dictionary = Collection.add_item("plate_armor", "B")   # 상한 +5
	_ok(Consumables.use_hammer(armor) == "ITEM_NONE_LEFT", "망치 없으면 못 씀")
	Consumables.add(Consumables.HAMMER, 2)
	_ok(Consumables.use_hammer(armor) == "" and int(armor["enh"]) == 1 and Consumables.count(Consumables.HAMMER) == 1, "장인의 망치: 방어구도 +1 확정")
	armor["enh"] = 5
	_ok(Consumables.use_hammer(armor) == "ENH_AT_CAP" and Consumables.count(Consumables.HAMMER) == 1, "상한이면 망치를 안 씀")
	Collection.remove_item(int(armor["uid"]))
	var c: Dictionary = Collection.add_char("paladin", "C")
	Consumables.add(Consumables.EXP_SCROLL, 2)
	_ok(Consumables.use_exp_scroll(c) == "" and int(c["level"]) == 2 and Consumables.count(Consumables.EXP_SCROLL) == 1, "성장의 두루마리: Lv1 → Lv2")
	c["level"] = Grades.level_cap("C")
	_ok(Consumables.use_exp_scroll(c) == "ITEM_LEVEL_CAP" and Consumables.count(Consumables.EXP_SCROLL) == 1, "레벨 상한이면 못 씀 (개수 그대로)")
	c["level"] = 5
	c["exp"] = 999999
	Consumables.use_exp_scroll(c)
	_ok(int(c["exp"]) < Collection.level_need(int(c["level"])), "두루마리 뒤 남은 경험치가 다음 필요량보다 작음")
	# 합성 결정: C는 같은 캐릭터 재료 2.5장 = 합성치 125% → 바로 B
	c = Collection.add_char("paladin", "A")
	Consumables.add(Consumables.FUSION_CRYSTAL, 3)
	var r: Dictionary = Consumables.use_fusion_crystal(c)
	var want: float = Fusion.grade_rate({"grade": "A"}) * Consumables.value(Consumables.FUSION_CRYSTAL)
	_ok(r["reason"] == "" and is_equal_approx(float(c["fusion"]), want) and c["grade"] == "A", "합성 결정: A 합성치 +%.3f" % want)
	var steps: int = 1
	while c["grade"] == "A" and steps < 10:
		Consumables.add(Consumables.FUSION_CRYSTAL, 1)
		r = Consumables.use_fusion_crystal(c)
		steps += 1
	_ok(c["grade"] == "S" and float(c["fusion"]) == 0.0, "결정 %d개로 A → S, 합성치 0으로" % steps)
	c["grade"] = "SSS"
	c["fusion"] = 0.0
	Consumables.add(Consumables.FUSION_CRYSTAL, 1)
	var before: int = Consumables.count(Consumables.FUSION_CRYSTAL)
	r = Consumables.use_fusion_crystal(c)
	_ok((r["reason"] != "" and Consumables.count(Consumables.FUSION_CRYSTAL) == before) or (r["reason"] == "" and Grades.awakening_open()),
			"SSS: 각성이 닫혀 있으면 못 씀 (%s)" % str(r["reason"]))
	_ok(Consumables.use_exp_scroll({}) == "ITEM_PICK_CHAR" and Consumables.use_hammer({}) == "ENH_PICK_EQUIP", "대상 없으면 이유 키")


# ---------------------------------------------------------------- 사냥 아이템

func _check_hunt() -> void:
	_reset_counts()
	_ok(Consumables.activate("rage_potion") == "ITEM_NONE_LEFT", "없으면 쓰기 못 함")
	_ok(Consumables.activate(Consumables.STONE) == "ITEM_NOT_HUNT", "강화석은 사냥 아이템이 아님")
	for id: String in ["rage_potion", "iron_potion", "phoenix_feather", "gold_charm"]:
		Consumables.add(id, 2)
	_ok(Consumables.activate("rage_potion") == "" and Consumables.count("rage_potion") == 1 and Consumables.is_pending("rage_potion"), "쓰기로 하면 개수 1 빠지고 대기")
	_ok(Consumables.activate("rage_potion") == "ITEM_ALREADY_READY", "같은 것은 한 층에 1개")
	Consumables.activate("iron_potion")
	Consumables.activate("phoenix_feather")
	_ok(Consumables.activate("gold_charm") == "ITEM_HUNT_FULL" and Consumables.count("gold_charm") == 2,
			"한 층에 %d개까지 (넘으면 개수 그대로)" % int(Consumables.rule("hunt_per_floor", 3)))
	_ok(Consumables.deactivate("iron_potion") and Consumables.count("iron_potion") == 2 and not Consumables.is_pending("iron_potion"), "취소하면 개수가 돌아옴")
	_ok(not Consumables.deactivate("iron_potion"), "대기 아닌 것은 취소 안 됨")
	var b: Dictionary = Consumables.take_buffs()
	_ok(b.has("rage_potion") and b.has("phoenix_feather") and Consumables.pending_buffs().is_empty(), "층에 들어가면 가져가고 목록 비움 %s" % str(b))
	_ok(Consumables.take_buffs().is_empty(), "두 번째 층에는 없음 (한 번만)")


# ---------------------------------------------------------------- 사냥 드롭

func _check_drops() -> void:
	_reset_counts()
	_ok(is_equal_approx(Consumables.drop_chance("monster"), Consumables.rule("drop_monster") / 100.0) and Consumables.drop_chance("boss") == 1.0,
			"드롭 확률: 몬스터 %.0f%%, 보스 100%%" % (Consumables.drop_chance("monster") * 100.0))
	_ok(is_equal_approx(Consumables.drop_chance("monster", 2.0), Consumables.drop_chance("monster") * 2.0), "행운의 클로버 ×2")
	_ok(Consumables.drop_chance("elite") > Consumables.drop_chance("monster") and Consumables.drop_chance("crate_gold") > Consumables.drop_chance("crate"),
			"정예 > 일반, 황금 상자 > 나무 상자")
	var id: String = Consumables.roll_drop("monster", 1.0, 0.0)
	_ok(id != "" and Consumables.count(id) == 1, "드롭 굴림 성공 → 개수 +1 (%s)" % id)
	_ok(Consumables.roll_drop("monster", 1.0, 0.99) == "", "굴림 실패 → 없음")
	_ok(Consumables.roll_drop("nothing", 1.0, 0.0) == "", "모르는 드롭 원천은 0%")
	# 가중치 분포: 20000번 고르면 강화석 비율이 가중치 비율과 비슷, 가중치 0은 안 나옴
	var counts: Dictionary = {}
	for i: int in 20000:
		var k: String = Consumables.pick_weighted("drop_weight")
		counts[k] = int(counts.get(k, 0)) + 1
	var total: float = 0.0
	for r: Dictionary in DataDB.get_table("consumables"):
		total += float(r["drop_weight"])
	var want: float = float(Consumables.row(Consumables.STONE)["drop_weight"]) / total
	_ok(absf(float(counts.get(Consumables.STONE, 0)) / 20000.0 - want) < 0.02, "강화석 드롭 비율 %.3f (가중치 %.3f)" % [float(counts.get(Consumables.STONE, 0)) / 20000.0, want])
	_ok(counts.size() == Consumables.ids().filter(func(i: String) -> bool: return float(Consumables.row(i)["drop_weight"]) > 0.0).size(),
			"드롭 가중치가 있는 %d종이 모두 나옴" % counts.size())
	var shop_counts: Dictionary = {}
	for i: int in 5000:
		shop_counts[Consumables.pick_weighted("shop_weight")] = true
	_ok(not shop_counts.has(Consumables.STONE), "상점 무작위 칸에는 강화석이 안 나옴 (강화석은 늘 있는 칸)")


# ---------------------------------------------------------------- 상점

func _check_shop() -> void:
	_reset_counts()
	var p: Dictionary = GameState.profile
	p["shop"]["tier"] = 0
	_ok(Consumables.buy(0) == "SHOP_LOCKED", "상점이 닫혀 있으면 못 삼")
	p["shop"]["tier"] = 1
	p["highest"] = 10
	Consumables.refresh_stock()
	var st: Array = Consumables.stock()
	var ids: Array = st.map(func(e: Dictionary) -> String: return String(e["id"]))
	_ok(st.size() == 1 + int(Consumables.rule("shop_slots", 4)) and ids[0] == Consumables.STONE and int(st[0]["left"]) == int(Consumables.rule("shop_stone_count")),
			"진열: 강화석 %d개 + 무작위 %d칸 %s" % [int(st[0]["left"]), st.size() - 1, str(ids)])
	var uniq: Dictionary = {}
	for i: String in ids:
		uniq[i] = true
	_ok(uniq.size() == ids.size(), "진열이 겹치지 않음")
	var base: int = int(Consumables.row(Consumables.STONE)["price"])
	_ok(Consumables.price(Consumables.STONE) == base, "섹터 1 가격 = 기본 %d" % base)
	p["highest"] = 30
	_ok(Consumables.price(Consumables.STONE) == roundi(base * (1.0 + Consumables.rule("price_sector_mult") * 1.0)), "섹터 2 가격 ×%.1f (%d)" % [1.0 + Consumables.rule("price_sector_mult"), Consumables.price(Consumables.STONE)])
	p["gold"] = 0
	_ok(Consumables.buy(0) == "SHOP_NO_GOLD", "금화 모자라면 못 삼")
	p["gold"] = 100000
	var gold0: int = int(p["gold"])
	_ok(Consumables.buy(0) == "" and Consumables.count(Consumables.STONE) == 1 and int(p["gold"]) == gold0 - Consumables.price(Consumables.STONE)
			and int(st[0]["left"]) == int(Consumables.rule("shop_stone_count")) - 1, "강화석 구매: 금화 빠지고 개수 +1, 남은 수 -1")
	while int(st[0]["left"]) > 0:
		Consumables.buy(0)
	_ok(Consumables.buy(0) == "SHOP_SOLD_OUT" and Consumables.buy(99) == "SHOP_SOLD_OUT", "다 사면 품절, 없는 칸도 품절")
	var before: Array = Consumables.stock().duplicate(true)
	GameState.on_floor_cleared(31, [])
	_ok(int(Consumables.stock()[0]["left"]) == int(Consumables.rule("shop_stone_count")), "층을 깨면 진열이 바뀜 (강화석 다시 %d개)" % int(Consumables.stock()[0]["left"]))
	Shop.refresh_stock()
	_ok(not Consumables.stock().is_empty(), "상점 단계가 열릴 때도 소모품 칸이 만들어짐")


# ---------------------------------------------------------------- 저장

func _check_save() -> void:
	_reset_counts()
	var p: Dictionary = GameState.profile
	Consumables.add(Consumables.STONE, 7)
	Consumables.add("rage_potion", 1)
	Consumables.activate("rage_potion")
	GameState.in_battle = false
	_ok(SaveManager.save_current(), "저장")
	var data: Dictionary = SaveManager.load_slot(int(GameState.difficulty))
	GameState.load_profile(data)
	_ok(Consumables.count(Consumables.STONE) == 7 and Consumables.is_pending("rage_potion") and not Consumables.stock().is_empty(),
			"불러오기: 개수·다음 층 아이템·상점 아이템 칸이 남음")
	var bad: Dictionary = GameState.profile.duplicate(true)
	bad["buffs"] = ["rage_potion", "rage_potion", "bogus", 5, Consumables.STONE]
	bad["shop"]["items"] = [{"id": "bogus", "left": 2}, {"id": Consumables.STONE, "left": -3}, "x"]
	bad["materials"][Consumables.STONE] = -4
	var fixes: int = GameState.sanitize(bad)
	_ok(bad["buffs"] == ["rage_potion"] and (bad["shop"]["items"] as Array).size() == 1 and int(bad["shop"]["items"][0]["left"]) == 0
			and int(bad["materials"][Consumables.STONE]) == 0 and fixes >= 6, "저장 검사: 잘못된 사냥 아이템·진열·개수 고침 (%d곳)" % fixes)
	var old: Dictionary = GameState.profile.duplicate(true)
	old.erase("buffs")
	GameState.sanitize(old)
	_ok(old.has("buffs") and (old["buffs"] as Array).is_empty(), "예전 저장(buffs 없음)도 빈 목록으로")


# ---------------------------------------------------------------- 실제 층

func _make_stage(floor_n: int) -> FloorStage:
	var s: FloorStage = (load("res://scenes/stages/floor.tscn") as PackedScene).instantiate() as FloorStage
	s.floor_override = floor_n
	s.auto_waves = false
	add_child(s)
	return s


func _check_stage() -> void:
	_reset_counts()
	var p: Dictionary = GameState.profile
	# 아무것도 안 쓴 층: 기준
	var s0: FloorStage = _make_stage(2)
	await get_tree().process_frame
	var gold_boxes0: int = s0.breakables.filter(func(b: Breakable) -> bool: return b.kind == "crate_gold").size()
	var dmg0: float = s0.party[0].party_damage_bonus
	_ok(s0.floor_buffs.is_empty() and is_equal_approx(s0.party[0].item_taken_mult, 1.0), "안 쓰면 효과 없음")
	s0.queue_free()
	await get_tree().process_frame
	GameState.in_battle = false
	for id: String in ["rage_potion", "iron_potion", "phoenix_feather", "treasure_map", "lucky_clover", "gold_charm"]:
		Consumables.add(id, 1)
	Consumables.activate("rage_potion")
	Consumables.activate("iron_potion")
	Consumables.activate("phoenix_feather")
	var s: FloorStage = _make_stage(2)
	await get_tree().process_frame
	_ok(s.floor_buffs.size() == 3 and Consumables.pending_buffs().is_empty(), "층에 들어가면 사냥 아이템 3개 적용, 대기 목록 비움")
	var rage: float = Consumables.value("rage_potion") / 100.0
	var iron: float = 1.0 - Consumables.value("iron_potion") / 100.0
	var phoenix: float = Consumables.value("phoenix_feather") / 100.0
	_ok(is_equal_approx(s.party[0].party_damage_bonus, dmg0 + rage), "분노의 물약: 주는 피해 +%d%% (%.2f)" % [roundi(rage * 100.0), s.party[0].party_damage_bonus])
	_ok(s.party.all(func(m: Player) -> bool: return is_equal_approx(m.item_taken_mult, iron)), "철벽의 물약: 파티 모두 받는 피해 ×%.2f" % iron)
	# 철벽: 실제 피해 비교
	var m0: Player = s.party[0]
	var hp0: int = m0.hp
	m0.item_taken_mult = 1.0
	m0.receive_hit({"damage": 100, "from_x": m0.position.x + 10.0, "stagger": 0.0})
	var d_plain: int = hp0 - m0.hp
	m0.heal(1000)
	await get_tree().create_timer(0.6).timeout
	hp0 = m0.hp
	m0.item_taken_mult = iron
	m0.receive_hit({"damage": 100, "from_x": m0.position.x + 10.0, "stagger": 0.0})
	var d_iron: int = hp0 - m0.hp
	_ok(d_plain > 0 and d_iron < d_plain, "철벽의 물약 실제 피해 %d → %d" % [d_plain, d_iron])
	m0.heal(1000)
	# 불사조: 모두 쓰러지면 한 번 되살아남
	for m: Player in s.party:
		m.hp = 0
		m._die()
	_ok(s.party.all(func(m: Player) -> bool: return not m.is_dead and m.hp == roundi(float(m.max_hp) * phoenix)) and s.phase != FloorStage.Phase.OVER,
			"불사조 깃털: 전멸 → 모두 HP %d%%로 부활" % roundi(phoenix * 100.0))
	await get_tree().create_timer(2.2).timeout
	for m: Player in s.party:
		m.hp = 0
		m._die()
	_ok(s.phase == FloorStage.Phase.OVER, "두 번째 전멸은 그대로 끝 (한 층에 한 번)")
	s.queue_free()
	await get_tree().process_frame
	GameState.in_battle = false
	# 보물 지도·클로버·드롭
	Consumables.activate("treasure_map")
	Consumables.activate("lucky_clover")
	var rules: Array[Dictionary] = DataDB.get_table("consumable_rules")
	var row: Dictionary = rules.filter(func(r: Dictionary) -> bool: return r["item"] == "drop_monster")[0]
	var old_rate: String = String(row["value"])
	row["value"] = "50"   # 클로버 ×2 → 100%
	var s2: FloorStage = _make_stage(2)
	await get_tree().process_frame
	var gold_boxes: int = s2.breakables.filter(func(b: Breakable) -> bool: return b.kind == "crate_gold").size()
	_ok(gold_boxes == gold_boxes0 + 1, "보물 지도: 황금 상자 %d → %d" % [gold_boxes0, gold_boxes])
	var mon: Monster = s2.spawn_monster_at(s2.party[0].position + Vector2(60, 0), 10)
	var stones_before: int = Consumables.owned().reduce(func(a: int, e: Dictionary) -> int: return a + int(e["count"]), 0)
	mon.receive_hit({"damage": 999999, "from_x": mon.position.x - 1.0, "stagger": 99.0})
	for i: int in 240:   # 쓰러지는 연출이 끝나야 died 신호
		if not s2.item_drops.is_empty():
			break
		await get_tree().process_frame
	var after: int = Consumables.owned().reduce(func(a: int, e: Dictionary) -> int: return a + int(e["count"]), 0)
	_ok(s2.item_drops.size() == 1 and after == stones_before + 1, "몬스터 처치 드롭 (50%% × 클로버 2 = 100%%): %s" % str(s2.item_drops))
	_ok(GameState.run.get("results", []).any(func(e: Dictionary) -> bool: return e["type"] == "material" and e["id"] == s2.item_drops[0]),
			"드롭이 결과 요약에 들어감")
	row["value"] = old_rate
	# 상자를 부수면 상자 드롭도 굴림 (황금 상자 40%: 확률을 100으로)
	var crow: Dictionary = rules.filter(func(r: Dictionary) -> bool: return r["item"] == "drop_crate_gold")[0]
	var old_c: String = String(crow["value"])
	crow["value"] = "100"
	var box: Breakable = s2.breakables.filter(func(b: Breakable) -> bool: return b.kind == "crate_gold")[0]
	var n0: int = s2.item_drops.size()
	s2._on_smashed(box, s2.party[0])
	_ok(s2.item_drops.size() == n0 + 1, "황금 상자를 부수면 아이템 드롭")
	crow["value"] = old_c
	# 황금 부적: 이 층에서 얻은 금화 ×2
	s2.floor_buffs["gold_charm"] = 2.0
	s2._gold_at_start = int(p["gold"])
	p["gold"] = int(p["gold"]) + 300
	GameState.in_battle = false
	s2._apply_gold_charm()
	_ok(int(p["gold"]) == s2._gold_at_start + 600, "황금 부적: 얻은 금화 300 → 600")
	s2._apply_gold_charm()
	_ok(int(p["gold"]) == s2._gold_at_start + 600, "황금 부적은 한 번만")
	s2.queue_free()
	await get_tree().process_frame
	GameState.in_battle = false
	# 지혜의 부적: 층 클리어 경험치 ×1.5
	var info1: Dictionary = GameState.on_floor_cleared(35, [], 1.0)
	p["cleared"].erase("35")
	var info2: Dictionary = GameState.on_floor_cleared(35, [], 1.5)
	_ok(int(info2["exp"]) == roundi(float(info1["exp"]) * 1.5), "지혜의 부적: 경험치 %d → %d" % [int(info1["exp"]), int(info2["exp"])])


# ---------------------------------------------------------------- 로비

func _check_lobby() -> void:
	_reset_counts()
	var p: Dictionary = GameState.profile
	GameState.in_battle = false
	p["shop"]["tier"] = 1
	p["gold"] = 100000
	Consumables.refresh_stock()
	var w: Dictionary = Collection.add_item("longsword", "A")
	Collection.equip(int(p["roster"][0]), int(w["uid"]))
	Consumables.add(Consumables.STONE, 30)
	Consumables.add(Consumables.PROTECT, 1)
	Consumables.add("gold_charm", 1)
	Consumables.add(Consumables.EXP_SCROLL, 1)
	var lobby: Control = (load("res://scenes/ui/lobby.tscn") as PackedScene).instantiate() as Control
	add_child(lobby)
	await get_tree().process_frame
	_ok(_find_button(lobby, tr("TAB_ITEMS")) != null, "로비에 가방 탭")
	_find_button(lobby, tr("TAB_ITEMS")).pressed.emit()
	await get_tree().process_frame
	_ok(_has_text(lobby, tr("ITEM_GOLD_CHARM")) and _has_text(lobby, tr("ITEM_ENHANCE_STONE")), "가방에 가진 아이템 목록")
	lobby.call("_item_select", "gold_charm")
	await get_tree().process_frame
	_ok(_has_text(lobby, Consumables.item_desc("gold_charm")), "고르면 설명")
	_find_button(lobby, tr("ITEM_READY")).pressed.emit()
	await get_tree().process_frame
	_ok(Consumables.is_pending("gold_charm") and _has_text(lobby, tr("ITEM_READY_LIST") % tr("ITEM_GOLD_CHARM")), "다음 층에 쓰기 → 대기 목록에 보임")
	_find_button(lobby, tr("ITEM_CANCEL")).pressed.emit()
	await get_tree().process_frame
	_ok(not Consumables.is_pending("gold_charm") and Consumables.count("gold_charm") == 1, "쓰기 취소 → 개수 돌아옴")
	# 성장의 두루마리: 대상 캐릭터 버튼을 누르면 레벨 +1
	lobby.call("_item_select", Consumables.EXP_SCROLL)
	await get_tree().process_frame
	var c: Dictionary = Collection.char_by_uid(int(p["roster"][0]))
	var lv: int = int(c["level"])
	lobby.call("_item_use", Consumables.EXP_SCROLL, int(c["uid"]))
	await get_tree().process_frame
	_ok(int(c["level"]) == lv + 1 and Consumables.count(Consumables.EXP_SCROLL) == 0, "가방에서 두루마리 쓰기 Lv%d → Lv%d" % [lv, int(c["level"])])
	# 무기 강화 화면
	lobby.call("_items_set_mode", "enhance")
	await get_tree().process_frame
	_ok(_has_text(lobby, tr("ENH_PICK_WEAPON")), "무기 강화: 무기를 고르라는 글")
	lobby.call("_enh_select", int(w["uid"]))
	await get_tree().process_frame
	_ok(_has_text(lobby, tr("ENH_RATE") % [roundi(Consumables.success_rate(0) * 100.0), 0]), "고른 무기의 성공 확률이 보임")
	var go: Button = _find_button(lobby, tr("ENH_DO"))
	_ok(go != null and not go.disabled, "강화하기 버튼 켜짐")
	var stones: int = Consumables.count(Consumables.STONE)
	go.pressed.emit()
	await get_tree().process_frame
	_ok(Consumables.count(Consumables.STONE) == stones - 1 and (_has_text(lobby, tr("ENH_SUCCESS") % int(w["enh"])) or _has_text(lobby, tr("ENH_FAIL") % int(w["enh"]))),
			"강화하기: 강화석 1개, 결과 글 (+%d)" % int(w["enh"]))
	lobby.call("_enh_toggle", "protect")
	await get_tree().process_frame
	_ok(_has_text(lobby, "☑ " + tr("ENH_PROTECT_TOGGLE") % 1), "하락 방지 부적 켜기")
	for i: int in 25:
		var b: Button = _find_button(lobby, tr("ENH_DO"))
		if b == null or b.disabled:
			break
		b.pressed.emit()
		await get_tree().process_frame
	_ok(int(w["enh"]) <= Grades.enhance_cap("A") and Consumables.count(Consumables.STONE) >= 0, "여러 번 눌러도 상한 +%d 안 (지금 +%d, 강화석 %d)" % [Grades.enhance_cap("A"), int(w["enh"]), Consumables.count(Consumables.STONE)])
	# 상점 소모품 칸
	_find_button(lobby, tr("TAB_SHOP")).pressed.emit()
	await get_tree().process_frame
	_ok(_has_text(lobby, tr("SHOP_ITEMS")), "상점에 소모품 칸")
	var n0: int = Consumables.count(Consumables.STONE)
	lobby.call("_buy_item", 0)
	await get_tree().process_frame
	_ok(Consumables.count(Consumables.STONE) == n0 + 1, "상점에서 강화석 사기")
	lobby.queue_free()
	await get_tree().process_frame


func _all(node: Node, out: Array) -> void:
	out.append(node)
	for ch: Node in node.get_children():
		_all(ch, out)


func _find_button(root: Node, text: String) -> Button:
	var nodes: Array = []
	_all(root, nodes)
	for n: Node in nodes:
		if n is Button and (n as Button).text == text and (n as Button).is_visible_in_tree():
			return n
	return null


func _has_text(root: Node, text: String) -> bool:
	var nodes: Array = []
	_all(root, nodes)
	for n: Node in nodes:
		if (n is Label and (n as Label).text.contains(text)) or (n is Button and (n as Button).text.contains(text)):
			return true
	return false
