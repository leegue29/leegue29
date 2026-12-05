extends Node
## 6단계 성장 시스템 점검: 새로 시작, 등급·능력치, 레벨, 합성, 경험치팩, 분해, 카드 보상, 상점, 저장·불러오기·복구.
## 실행 (game 폴더에서):
##   godot --headless --path . res://tests/meta_check.tscn
## 실제 저장은 건드리지 않음 (user://test_saves/ 를 씀).

var _fails: int = 0


func _ok(cond: bool, text: String) -> void:
	print("[MetaCheck] %s %s" % ["OK  " if cond else "FAIL", text])
	if not cond:
		_fails += 1


func _ready() -> void:
	seed(12345)
	SaveManager.use_dir("user://test_saves/")
	for d: int in 3:
		SaveManager.delete_slot(d)
	_start()
	_stats()
	_levels()
	_fusion()
	_cards()
	_shop()
	_save_load()
	_bag_and_sanitize()
	_auto_fusion()
	print("[MetaCheck] 결과: 실패 %d개" % _fails)
	SaveManager.use_dir(SaveManager.SAVE_DIR)
	get_tree().quit(0 if _fails == 0 else 1)


func _start() -> void:
	GameState.new_profile(GameState.Difficulty.NORMAL, "mage")
	var p: Dictionary = GameState.profile
	var ids: Array = p["chars"].map(func(c: Dictionary) -> String: return c["id"])
	_ok(ids == ["mage", "apprentice_mage", "apprentice_mage"], "새로 시작: 매직 유저 1 + 마법 견습생 2 (%s)" % str(ids))
	_ok(p["roster"].size() == 2, "새로 시작: 출진 명단 2명 (직업 + 하위 1장)")


func _stats() -> void:
	var row: Dictionary = DataDB.get_row("class_base_stats", "class", "fighter")
	var c: Dictionary = {"id": "fighter", "class": "fighter", "sub": false, "level": 1, "grade": "C"}
	var s_c: Dictionary = Combat.member_stats(row, c)
	var b2: Dictionary = c.duplicate()
	b2["grade"] = "S"
	var s_s: Dictionary = Combat.member_stats(row, b2)
	var sub: Dictionary = c.duplicate()
	sub["sub"] = true
	var s_sub: Dictionary = Combat.member_stats(row, sub)
	# HP = 100 + CON×12 + 레벨×8 → CON만 등급 배율을 받음
	_ok(s_c["max_hp"] == 100 + 14 * 12 + 8, "파이터 C Lv1 HP %d (기대 276)" % s_c["max_hp"])
	_ok(s_s["max_hp"] == roundi(100 + 14 * 1.6 * 12 + 8), "S 등급 배율 1.6 → HP %d" % s_s["max_hp"])
	_ok(s_sub["max_hp"] == roundi(100 + 14 * 0.7 * 12 + 8), "하위 캐릭터 스탯 70%% → HP %d" % s_sub["max_hp"])
	var armed: Dictionary = c.duplicate()
	armed["weapon"] = {"kind": "longsword", "grade": "B", "enh": 5}
	var s_w: Dictionary = Combat.member_stats(row, armed)
	var want: float = 40.0 * 1.15 * 1.2 + 14 * 2
	_ok(absf(s_w["phys_attack"] - want) < 0.01, "롱소드 B +5: 40 × 1.15 × 1.2 + STR×2 = %.1f (기대 %.1f)" % [s_w["phys_attack"], want])


func _levels() -> void:
	_ok(Collection.level_need(10) == 3162, "레벨업 필요 경험치 Lv10 = %d (기획서 약 3,160)" % Collection.level_need(10))
	var c: Dictionary = Collection.add_char("fighter", "C")
	var up: int = Collection.add_char_exp(c, 999999)
	_ok(int(c["level"]) == 20, "C 등급 레벨 상한 20 (경험치를 많이 줘도 Lv%d)" % int(c["level"]))
	var info: Dictionary = GameState.on_floor_cleared(1, [c["uid"]])
	var fe: int = int(DataDB.get_tuning()["progression"]["floor_exp"])
	_ok(info["first"] and int(info["exp"]) == fe, "1층 첫 클리어 경험치 %d" % int(info["exp"]))
	var info2: Dictionary = GameState.on_floor_cleared(1, [c["uid"]])
	_ok(not info2["first"] and int(info2["exp"]) == fe / 2, "다시 클리어는 절반 %d" % int(info2["exp"]))
	_ok(up >= 19, "레벨 %d 올랐음" % up)


func _fusion() -> void:
	var p: Dictionary = GameState.profile
	p["gold"] = 100000
	var a: Dictionary = Collection.add_char("fighter", "C")
	var b: Dictionary = Collection.add_char("fighter", "C")
	# 재료 1개 = 대상 등급 비율 (C 50%): 같은 C 파이터 2개째에 B (2026-11-27 등급별 비율 ×5)
	var r: Dictionary = Fusion.apply(a, b, true)
	_ok(r["ok"] and not r["grade_up"] and is_equal_approx(float(a["fusion"]), 0.5), "C 파이터 + C 파이터 1개 = 50%%, 등급 그대로 (%.2f)" % float(a["fusion"]))
	var n: int = 1
	while a["grade"] == "C" and n < 20:
		r = Fusion.apply(a, Collection.add_char("fighter", "C"), true)
		n += 1
	_ok(a["grade"] == "B" and n == 2, "C 파이터 재료 %d개째에 B (기대 2)" % n)
	_ok(is_equal_approx(Fusion.grade_rate(a), 0.35) and is_equal_approx(Fusion.grade_rate({"grade": "A"}), 0.25) and is_equal_approx(Fusion.grade_rate({"grade": "SSS"}), 0.05),
			"등급별 비율 B 35% · A 25% · SSS 5%")
	var k: float = Fusion.grade_rate(a)   # 아래 관계 배율은 이 비율에 곱해짐
	var elf: Dictionary = Collection.add_char("elf", "B")
	var pv: Dictionary = Fusion.preview(a, elf, true)
	_ok(is_equal_approx(float(pv["gain"]), 0.5 * k), "B 파이터 + B 엘프 = 35%% × 0.5 (%.1f%%)" % (float(pv["gain"]) * 100))
	var low: Dictionary = Collection.add_char("fighter", "C")
	_ok(is_equal_approx(float(Fusion.preview(a, low, true)["gain"]), 0.5 * k), "B 파이터 + C 파이터 = 35% × 0.5")
	var low_other: Dictionary = Collection.add_char("elf", "C")
	_ok(is_equal_approx(float(Fusion.preview(a, low_other, true)["gain"]), 0.25 * k), "B 파이터 + C 엘프 = 35% × 0.25")
	var sq: Dictionary = Collection.add_char("squire", "B")
	_ok(is_equal_approx(float(Fusion.preview(a, sq, true)["gain"]), 0.25 * k), "B 파이터 + B 견습 검사 = 35% × 0.25 (기획서 2-6)")
	var acol: Dictionary = Collection.add_char("acolyte", "B")
	_ok(is_equal_approx(float(Fusion.preview(a, acol, true)["gain"]), 0.125 * k), "B 파이터 + B 수련 사제 = 35% × 0.125")
	_ok(not Fusion.preview(sq, a, true)["ok"], "직업 캐릭터는 하위 캐릭터의 재료로 못 씀")
	var gold0: int = int(p["gold"])
	Fusion.apply(a, sq, true)
	_ok(gold0 - int(p["gold"]) == 150, "하위 캐릭터를 재료로 쓰면 비용 절반 (B 300 → %d)" % (gold0 - int(p["gold"])))
	var sword1: Dictionary = Collection.add_item("longsword", "C")
	var sword2: Dictionary = Collection.add_item("longsword", "C")
	var mace: Dictionary = Collection.add_item("mace", "C")
	var plate: Dictionary = Collection.add_item("plate_armor", "C")
	_ok(is_equal_approx(float(Fusion.preview(sword1, mace, false)["gain"]), 0.5 * Fusion.grade_rate(sword1)), "롱소드 + 메이스(같은 칸 다른 종류) = 50% × 0.5")
	_ok(not Fusion.preview(sword1, plate, false)["ok"], "무기 + 갑옷(다른 칸)은 합성 불가")
	sword1["fusion"] = 0.9
	Fusion.apply(sword1, sword2, false)
	_ok(sword1["grade"] == "B", "롱소드 C 막대 90% + C 1개(50%) → B")
	p["packs"]["equip_L"] = 1
	var up: int = Fusion.use_pack(sword1, false, "equip_L")
	# 필요 강화 경험치 50 × 단계 (2026-11-28): +1~+5 = 750 ≤ 2000 → B 상한 +5에서 멈춤
	_ok(int(sword1["enh"]) == 5, "장비 경험치팩(대) 2000 → 강화 +%d (B 상한 +5)" % int(sword1["enh"]))
	p["packs"]["equip_L"] = 3
	Fusion.use_pack(sword1, false, "equip_L")
	_ok(int(sword1["enh"]) == 5 and int(p["packs"]["equip_L"]) == 3, "상한 +5에서는 팩을 안 씀 (+%d, 남은 팩 %d)" % [int(sword1["enh"]), int(p["packs"]["equip_L"])])
	var top: Dictionary = Collection.add_char("dwarf", "SSS")
	_ok(not Fusion.preview(top, Collection.add_char("dwarf", "C"), true)["ok"], "SSS는 더 못 올림")
	var g: int = Fusion.dismantle(top, true)
	_ok(g == 6000, "SSS 분해 → 금화 %d (기획서 6,000)" % g)
	_ok(up >= 0, "경험치팩 사용됨")
	# 장착
	var fighter: Dictionary = a
	_ok(Collection.equip(int(fighter["uid"]), int(sword1["uid"])), "파이터가 롱소드 장착")
	_ok(not Collection.equip(int(fighter["uid"]), int(mace["uid"])), "파이터는 메이스를 못 낌")


func _cards() -> void:
	var dist: Dictionary = {}
	var max_step: int = 0
	for i: int in 2000:
		var g: String = CardRewards.roll_grade("normal", "C", "B")
		dist[g] = int(dist.get(g, 0)) + 1
	var c_rate: float = float(dist.get("C", 0)) / 2000.0
	var b_rate: float = float(dist.get("B", 0)) / 2000.0
	_ok(absf(c_rate - 0.95) < 0.03 and absf(b_rate - 0.05) < 0.02, "1섹터 일반 카드: C %.1f%% / B %.1f%% (기대 95/5, -1은 C로)" % [c_rate * 100, b_rate * 100])
	for i: int in 300:
		max_step = maxi(max_step, Grades.step(CardRewards.roll_grade("dragon_1", "S", "A")))
	_ok(max_step <= Grades.step("A"), "드래곤 +1 카드도 섹터 최고 등급(A)을 못 넘음")
	var r: Dictionary = CardRewards.roll(5, "elite_boss", true)
	var types: Array = r["cards"].map(func(c: Dictionary) -> String: return c["type"])
	_ok(types.size() == 3 and types[0] == "equip" and types[1] == "character" and int(r["picks"]) == 1, "첫 클리어 카드: 장비·캐릭터·랜덤 중 1장 %s" % str(types))
	var rd: Dictionary = CardRewards.roll(20, "dragon", true)
	_ok(int(rd["picks"]) == 2, "드래곤 첫 클리어는 2장 고름")
	var rr: Dictionary = CardRewards.roll(3, "event", false)
	_ok(rr["cards"][1]["type"] in ["gold", "char_pack", "equip_pack"], "다시 클리어: 2·3번째는 금화 또는 경험치팩")
	var gold_card: Dictionary = CardRewards._make("gold", 10, "C")
	_ok(int(gold_card["amount"]) == (50 + 10 * 10) * 3, "10층(보스) 금화 카드 %d (기대 450)" % int(gold_card["amount"]))
	var before: int = GameState.profile["chars"].size()
	CardRewards.grant({"type": "character", "id": "pickpocket", "grade": "C", "count": 2})
	_ok(GameState.profile["chars"].size() == before + 2, "하위 캐릭터 카드는 2장")
	_ok(CardRewards.auto_pick([{"type": "gold", "grade": "C"}, {"type": "equip", "grade": "B"}, {"type": "character", "grade": "C"}], "equip") == 1,
			"자동 카드 선택: 장비 우선")


func _shop() -> void:
	var p: Dictionary = GameState.profile
	_ok(not Shop.is_open() or Shop.tier() == 0, "처음에는 상점이 닫혀 있음")
	GameState.on_floor_cleared(10, [])
	_ok(Shop.tier() == 1 and Shop.stock().size() == 6, "10층 첫 클리어 → 상점 1단계, 진열 6칸")
	var grades_ok: bool = true
	for e: Dictionary in Shop.stock():
		if Grades.step(e["grade"]) > Grades.step("C") and not e.get("guarantee", false):   # 도전 조건 보장 칸은 조건 등급
			grades_ok = false
	_ok(grades_ok, "1섹터 진열은 C·일반 이하만")
	var sub_price: int = Shop.direct_price("C", true)
	_ok(Shop.direct_price("C", false) == 200 and sub_price == 100, "가격: C 200, 하위 캐릭터 절반 %d" % sub_price)
	_ok(Shop.random1_price() == 300 and Shop.random10_price() == 2700, "랜덤 1회 %d, 10연 %d" % [Shop.random1_price(), Shop.random10_price()])
	p["gold"] = 10000
	var n: int = Collection.inventory_count()
	_ok(Shop.buy(0) == "" and Collection.inventory_count() == n + 1, "직접 구매")
	_ok(Shop.buy(0) == "SHOP_SOLD_OUT", "같은 칸은 다시 못 삼")
	var d: Dictionary = Shop.draw(10)
	_ok(d["error"] == "" and d["cards"].size() == 10, "랜덤 10연")
	p["gold"] = 0
	_ok(Shop.draw(1)["error"] == "SHOP_NO_GOLD", "금화가 없으면 못 뽑음")


func _save_load() -> void:
	var p: Dictionary = GameState.profile
	p["gold"] = 4321
	_ok(SaveManager.save_current(), "저장")
	SaveManager.save_current()
	SaveManager.save_current()
	var path: String = SaveManager.slot_path(int(GameState.difficulty))
	_ok(FileAccess.file_exists(path + ".bak1") and FileAccess.file_exists(path + ".bak2"), "이전 저장 2개 보관 (.bak1 .bak2)")
	var loaded: Dictionary = SaveManager.load_slot(int(GameState.difficulty))
	_ok(int(loaded.get("gold", -1)) == 4321 and loaded["chars"].size() == p["chars"].size(), "불러오기: 금화·캐릭터 수 같음")
	_ok(typeof(loaded["chars"][0]["uid"]) == TYPE_INT, "불러온 숫자가 정수로 돌아옴")
	# 서명 (2026-11-27 플레이 테스트 3-1): 금화만 고치고 서명은 그대로 → 거부, 백업(4321)으로
	var body: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	_ok(body.has("sig") and not body.has("checksum") and String(body["sig"]) == SaveManager.sign_text(String(body["data"])), "저장 파일에 HMAC 서명")
	_ok(SaveManager.sign_text("a") != "a".sha256_text() and SaveManager.sign_text("a").length() == 64, "서명은 키 없는 SHA-256과 다름")
	var hacked: Dictionary = JSON.parse_string(String(body["data"]))
	hacked["gold"] = 999999
	body["data"] = JSON.stringify(hacked)
	body["checksum"] = String(body["data"]).sha256_text()   # 예전 방식으로 검사값을 다시 계산해도
	var hf: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	hf.store_string(JSON.stringify(body))
	hf.close()
	_ok(int(SaveManager.load_slot(int(GameState.difficulty)).get("gold", -1)) == 4321, "고친 파일은 서명이 안 맞아 백업으로")
	SaveManager.save_current()
	# 본 파일을 망가뜨리면 백업으로 복구
	var f: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	f.store_string("{broken")
	f.close()
	var recovered: Dictionary = SaveManager.load_slot(int(GameState.difficulty))
	_ok(int(recovered.get("gold", -1)) == 4321, "저장 파일이 깨지면 .bak1로 복구")
	GameState.in_battle = true
	_ok(not SaveManager.save_current(), "전투 중에는 저장 안 함")
	GameState.in_battle = false
	var sum: Dictionary = SaveManager.slot_summary(int(GameState.difficulty))
	_ok(int(sum.get("gold", 0)) == 4321, "슬롯 요약")


## 가방이 차면 카드는 분해 금화로 / 불러오기 검사 (2026-11-27 플레이 테스트 1-3·1-5)
func _bag_and_sanitize() -> void:
	GameState.new_profile(GameState.Difficulty.NORMAL, "fighter")
	var p: Dictionary = GameState.profile
	var cap: int = int(DataDB.get_tuning()["progression"]["inventory_cap"])
	while Collection.inventory_count() < cap - 1:
		Collection.add_item("longsword", "C")
	var gold0: int = int(p["gold"])
	var got: int = CardRewards.grant({"type": "character", "id": "squire", "grade": "B", "count": 3})
	_ok(Collection.inventory_count() == cap, "가방 1칸 남았을 때 3장 카드 → 1장만 들어감 (%d/%d)" % [Collection.inventory_count(), cap])
	_ok(got == 2 * Grades.dismantle_gold("B") and int(p["gold"]) == gold0 + got, "넘친 2장은 분해 금화 %d" % got)
	_ok(CardRewards.grant({"type": "equip", "kind": "mace", "grade": "C"}) == Grades.dismantle_gold("C") and Collection.inventory_count() == cap,
			"가득 찬 가방에 장비 카드 → 금화")

	# 불러오기 검사: 빠진 키·이상한 값
	var main_uid: int = int(p["roster"][0])
	var bad: Dictionary = {"difficulty": 7, "gold": -50, "highest": 999, "uid_next": 1,
			"chars": [{"uid": main_uid, "id": "fighter", "grade": "Z", "level": 500, "fusion": 3.0, "stars": 9},
				{"uid": 77, "id": "no_such_hero", "grade": "C"}, "junk", {"uid": main_uid, "id": "fighter", "grade": "C"}],
			"items": [{"uid": 90, "kind": "longsword", "grade": "C", "enh": 99, "owner": 12345},
				{"uid": 91, "kind": "laser_gun", "grade": "C"}],
			"roster": [main_uid, main_uid, 77, "x"], "packs": {"char_S": -3}}
	var fixes: int = GameState.sanitize(bad)
	_ok(fixes > 0 and bad.has("shop") and bad.has("settings") and bad.has("flags") and bad.has("cleared") and bad["packs"].has("equip_L"),
			"빠진 키를 기본값으로 채움 (고친 곳 %d)" % fixes)
	_ok(int(bad["difficulty"]) == 2 and int(bad["gold"]) == 0 and int(bad["highest"]) == int(DataDB.get_tuning()["floors"].get("max_floor", 20)),
			"난이도·금화·최고층을 범위 안으로")
	_ok(bad["chars"].size() == 1 and bad["chars"][0]["grade"] == "C" and int(bad["chars"][0]["level"]) == Grades.level_cap("C")
			and float(bad["chars"][0]["fusion"]) < 1.0 and int(bad["chars"][0]["stars"]) == 0, "모르는·겹친 캐릭터 빼고, 등급·레벨·막대·별 고침")
	_ok(bad["items"].size() == 1 and int(bad["items"][0]["enh"]) == Grades.enhance_cap("C") and int(bad["items"][0]["owner"]) == 0,
			"모르는 장비 빼고, 강화 상한·없는 주인 고침")
	_ok(bad["roster"] == [main_uid] and int(bad["uid_next"]) > 90 and int(bad["packs"]["char_S"]) == 0, "명단·uid·팩 수 고침")
	GameState.load_profile(bad)
	_ok(Collection.formation_grid().size() >= 0 and Collection.inventory_count() == 2, "고친 저장으로 불러오기")
	var good: Dictionary = GameState.profile.duplicate(true)
	_ok(GameState.sanitize(good) == 0, "정상 저장은 고칠 곳 0")


## 남은 장수 힌트·같은 것 자동 합성 (2026-11-27 플레이 테스트 4장 5·6번)
func _auto_fusion() -> void:
	GameState.new_profile(GameState.Difficulty.NORMAL, "fighter")
	var p: Dictionary = GameState.profile
	p["gold"] = 100000
	var t: Dictionary = Collection.add_char("fighter", "C")
	_ok(Fusion.same_needed(t, true) == 2, "C 파이터: 다음 단계까지 같은 C 파이터 2장 (%d)" % Fusion.same_needed(t, true))
	t["fusion"] = 0.5
	_ok(Fusion.same_needed(t, true) == 1, "막대 절반이면 1장")
	t["fusion"] = 0.0
	var roster_uid: int = int(p["roster"][0])   # 출진 중인 C 파이터 (아끼는 재료)
	var a: Dictionary = Collection.add_char("fighter", "C")
	var b: Dictionary = Collection.add_char("fighter", "C")
	var c: Dictionary = Collection.add_char("fighter", "C")
	var elf: Dictionary = Collection.add_char("elf", "C")
	var big: Dictionary = Collection.add_char("fighter", "A")
	var plan: Dictionary = Fusion.auto_plan(t, true)
	_ok(plan["uids"].size() == 2 and not plan["uids"].has(roster_uid) and not plan["uids"].has(int(elf["uid"])) and not plan["uids"].has(int(big["uid"])),
			"자동 합성 계획: 같은 C 파이터 2장만 (출진·다른 캐릭터·더 높은 등급 빼고) %s" % str(plan["uids"]))
	var gold0: int = int(p["gold"])
	var r: Dictionary = Fusion.auto_apply(t, true)
	_ok(r["count"] == 2 and r["grade_up"] and t["grade"] == "B" and int(p["gold"]) == gold0 - int(plan["cost"]), "자동 합성 → B, 금화 %d" % int(plan["cost"]))
	_ok(not Collection.char_by_uid(int(c["uid"])).is_empty() and not Collection.char_by_uid(roster_uid).is_empty() and not Collection.char_by_uid(int(elf["uid"])).is_empty(),
			"단계에 닿으면 멈춤: 남은 C 파이터·출진 캐릭터·엘프는 그대로")
	_ok(Fusion.auto_plan(t, true)["uids"].size() == 1 and is_equal_approx(Fusion.preview(t, c, true)["gain"], 0.5 * Fusion.grade_rate(t)),
			"B가 된 뒤 남은 C 파이터는 반만 채움 (그래도 계획에 들어감)")
	p["gold"] = 0
	_ok(Fusion.auto_plan(t, true)["uids"].is_empty(), "금화가 없으면 자동 합성 없음")
	var sw: Dictionary = Collection.add_item("longsword", "C")
	Collection.add_item("longsword", "C")
	var eq: Dictionary = Collection.add_item("longsword", "C")
	Collection.equip(int(t["uid"]), int(eq["uid"]))
	Collection.add_item("mace", "C")
	p["gold"] = 100000
	_ok(Fusion.same_needed(sw, false) == 2 and Fusion.auto_plan(sw, false)["uids"].size() == 1, "장비: 같은 롱소드만, 끼고 있는 것·메이스는 빼고 1개")
