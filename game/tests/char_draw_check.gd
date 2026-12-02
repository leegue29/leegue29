extends Node
## 캐릭터 얻는 방식 (2026-11-30): 층 카드의 캐릭터는 하위 캐릭터만, 10층 단위 첫 클리어에 캐릭터 뽑기.
## 실행 (game 폴더에서):
##   godot --headless --path . --fixed-fps 60 res://tests/char_draw_check.tscn

var _fails: int = 0


func _ok(cond: bool, text: String) -> void:
	print("[CharDrawCheck] %s %s" % ["OK  " if cond else "FAIL", text])
	if not cond:
		_fails += 1


func _ready() -> void:
	SaveManager.use_dir("user://test_saves/")
	var cfg: Dictionary = DataDB.get_tuning()["char_draw"]
	_ok(CardRewards.has_char_draw(10, true) and CardRewards.has_char_draw(20, true) and CardRewards.has_char_draw(40, true), "10·20·40층 첫 클리어에 뽑기")
	_ok(not CardRewards.has_char_draw(10, false) and not CardRewards.has_char_draw(9, true) and not CardRewards.has_char_draw(15, true), "반복 클리어·다른 층은 뽑기 없음")
	for d: int in [0, 1, 2]:
		GameState.new_profile(d as GameState.Difficulty, "fighter")
		var n: int = int(cfg["choices"][str(d)])
		var grades: Dictionary = {}
		var bad: int = 0
		for i: int in 300:
			var f: int = [10, 20, 30, 40][i % 4]
			var cards: Array = CardRewards.char_draw(f)
			var ids: Dictionary = {}
			var cap: String = CardRewards._caps(f)["dragon_max"] if FloorPlan.build(f)["type"] == "dragon" else CardRewards.card_max(f)
			for c: Dictionary in cards:
				ids[c["id"]] = true
				grades[c["grade"]] = int(grades.get(c["grade"], 0)) + 1
				if Collection.is_sub(String(c["id"])) or Grades.step(c["grade"]) > Grades.step(cap) or int(c["count"]) != 1:
					bad += 1
			if cards.size() != n or ids.size() != n:
				bad += 1
		_ok(bad == 0, "난이도 %d: 뽑기 카드 %d장, 서로 다른 직업 캐릭터, 최고 등급 이하 (등급 분포 %s)" % [d, n, str(grades)])
		# 층 카드의 캐릭터는 하위 캐릭터만, 장 수는 난이도별
		var subs_ok: bool = true
		for i: int in 200:
			var c: Dictionary = CardRewards._make("character", 5, "C")
			if not Collection.is_sub(String(c["id"])) or int(c["count"]) != int(cfg["sub_copies"][str(d)]):
				subs_ok = false
		_ok(subs_ok, "난이도 %d: 층 카드 캐릭터는 하위 캐릭터 %d장" % [d, int(cfg["sub_copies"][str(d)])])
	# 아직 없는 직업이 더 잘 나옴: 파이터만 있을 때 파이터가 뽑기에 나오는 비율 < 1/2
	GameState.new_profile(GameState.Difficulty.NORMAL, "fighter")
	var fighter: int = 0
	for i: int in 600:
		for c: Dictionary in CardRewards.char_draw(10):
			if c["id"] == "fighter":
				fighter += 1
	_ok(float(fighter) / 600.0 < 0.5, "이미 있는 직업(파이터)은 덜 나옴: %.0f%%" % (100.0 * fighter / 600.0))
	GameState.new_profile(GameState.Difficulty.HARD, "fighter")
	# 조건 직업 보장 (어려움): 파이터만 있으면 10층 뽑기에 20층 조건 직업(화염: 매직 유저·드워프)이 늘 1장 이상
	var need: Array = CardRewards._needed_classes(20)
	var always: bool = not need.is_empty()
	for i: int in 200:
		var has: bool = false
		for c: Dictionary in CardRewards.char_draw(10):
			has = has or need.has(String(c["id"]))
		always = always and has
	_ok(always, "조건 직업 보장: 10층 뽑기에 %s 중 1장 이상" % str(need))
	# 뽑은 캐릭터 처음 레벨 = 레벨 높은 5명 평균 × level_ratio
	for c: Dictionary in GameState.profile["chars"]:
		c["level"] = 20
	CardRewards.grant({"type": "character", "id": "mage", "grade": "B", "count": 1, "draw": true})
	var drawn: Dictionary = GameState.profile["chars"][-1]
	var want: int = mini(roundi(20.0 * float(cfg["level_ratio"])), Grades.level_cap("B"))
	_ok(int(drawn["level"]) == want, "뽑은 캐릭터 레벨 %d (기대 %d)" % [int(drawn["level"]), want])
	# 초보팩 (2026-12-02): 모든 난이도, 없는 직업 캐릭터 1 + 그 직업 무기 또는 방어구 1, 명단에 넣고 장비를 끼움, 한 번만
	var tun: Dictionary = DataDB.get_tuning()
	for d: int in [0, 1, 2]:
		var bad_pack: int = 0
		var kinds: Dictionary = {}
		for i: int in 40:
			GameState.new_profile(d as GameState.Difficulty, "fighter")
			if not CardRewards.starter_pack_pending():
				bad_pack += 1
				continue
			var pack: Array = CardRewards.open_starter_pack()
			var grade: String = CardRewards.sector_grade(1)
			var ch: Dictionary = GameState.profile["chars"][-1]
			var it: Dictionary = GameState.profile["items"][-1]
			var cls: String = String(ch["id"])
			kinds[String(it["kind"])] = true
			if pack.size() != 2 or cls == "fighter" or Collection.is_sub(cls) or String(pack[0]["id"]) != cls \
					or String(ch["grade"]) != grade or String(it["grade"]) != grade \
					or not [String(tun["class_weapon"][cls]), String(tun["class_armor"][cls])].has(String(it["kind"])) \
					or int(it["owner"]) != int(ch["uid"]) or not GameState.profile["roster"].has(ch["uid"]) \
					or not CardRewards.open_starter_pack().is_empty() or CardRewards.starter_pack_pending():
				bad_pack += 1
		_ok(bad_pack == 0, "난이도 %d 초보팩: 새 직업 캐릭터 %s + 그 직업 무기·방어구, 명단·장착, 한 번만 (장비 %d종)" % [d, CardRewards.sector_grade(1), kinds.size()])
	# 상점에서 산 직업 캐릭터도 처음 레벨을 파티에 맞춤 (shop.level_match), 하위 캐릭터는 Lv1
	GameState.new_profile(GameState.Difficulty.NORMAL, "fighter")
	for c: Dictionary in GameState.profile["chars"]:
		c["level"] = 20
	GameState.profile["gold"] = 99999
	GameState.profile["shop"]["tier"] = 1
	GameState.profile["shop"]["stock"] = [
		{"type": "character", "id": "mage", "grade": "B", "count": 1, "sold": false, "price": 600},
		{"type": "character", "id": Collection.sub_of("elf"), "grade": "B", "count": 1, "sold": false, "price": 300}]
	Shop.buy(0)
	var bought: Dictionary = GameState.profile["chars"][-1]
	Shop.buy(1)
	var sub_bought: Dictionary = GameState.profile["chars"][-1]
	_ok(int(bought["level"]) == want and int(sub_bought["level"]) == 1, "상점 직업 캐릭터 레벨 %d (기대 %d), 하위 캐릭터 Lv%d" % [int(bought["level"]), want, int(sub_bought["level"])])
	for k: String in ["DRAW_TITLE", "DRAW_SUB", "DRAW_PICK", "STARTER_TITLE", "STARTER_SUB", "STARTER_CLOSE", "STARTER_DONE"]:
		_ok(tr(k) != k, "번역 %s" % k)
	GameState.profile = {}
	print("[CharDrawCheck] 결과: 실패 %d개" % _fails)
	get_tree().quit(0 if _fails == 0 else 1)
