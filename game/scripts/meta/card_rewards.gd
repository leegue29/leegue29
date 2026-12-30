class_name CardRewards
extends RefCounted
## 받는 것(카드·캡슐) 하나를 만들고 주는 규칙 (기획서 3-1, 3-2). 2026-12-28부터 무엇을 받을지는 인형뽑기(claw.gd)로 정함.
## 등급 확률: data/card_grade_rates.csv / 최고 등급: data/card_grade_caps.csv
##
## 카드 = {type: character|equip|item|gold|char_pack|equip_pack, id, kind, element, grade, count, amount, size}
## 캐릭터 얻는 방식 (2026-11-30 사용자 결정): 보통 뽑기의 캐릭터는 하위 캐릭터만. 직업 캐릭터는
## 10층 단위 층을 처음 깰 때 받는 특별 코인으로 — 직업 캐릭터만 든 기계. 등급은 난이도별 (tuning char_draw)


static func _cfg() -> Dictionary:
	return DataDB.get_tuning()["cards"]


## 섹터 카드 등급과 최고 등급. 표(card_grade_caps)는 보통 기준이고, 난이도별 섹터 카드 등급(8-2)만큼 최고 등급도 같이 옮김
static func _caps(floor_num: int) -> Dictionary:
	var sector: int = FloorPlan.sector_of(floor_num)
	var base: Dictionary = {"sector_grade": "C", "card_max": "B", "dragon_max": "A"}
	for row: Dictionary in DataDB.get_table("card_grade_caps"):
		var nums: Array[float] = []
		var re: RegEx = RegEx.create_from_string("[0-9]+")
		for m: RegExMatch in re.search_all(String(row["sectors"]).split("(")[0]):
			nums.append(float(m.get_string()))
		if nums.size() >= 1 and sector >= int(nums[0]) and sector <= int(nums[nums.size() - 1]):
			base = row
			break
	var g: String = DifficultyRules.sector_card_grade(sector, String(base["sector_grade"]))
	var shift: int = Grades.step(g) - Grades.step(String(base["sector_grade"]))
	return {"sector_grade": g, "card_max": Grades.from_step(Grades.step(String(base["card_max"])) + shift),
			"dragon_max": Grades.from_step(Grades.step(String(base["dragon_max"])) + shift)}


## 층을 처음 깼을 때 고른 카드와 따로 주는 경험치팩 (tuning cards.first_clear_pack, 없으면 {})
static func first_clear_bonus(floor_num: int) -> Dictionary:
	var order: Array = _cfg().get("first_clear_pack", [])
	if order.is_empty():
		return {}
	return _make(String(order[(maxi(1, floor_num) - 1) % order.size()]), floor_num, "C")


static func card_max(floor_num: int) -> String:
	return _caps(floor_num)["card_max"]


static func sector_grade(floor_num: int) -> String:
	return _caps(floor_num).get("sector_grade", "C")


## 확률표 한 줄로 등급 뽑기. rates 열: m2(-2), m1(-1), p0(기준), p1(+1)
static func roll_grade(kind: String, base: String, cap: String) -> String:
	var row: Dictionary = DataDB.get_row("card_grade_rates", "kind", kind)
	var offsets: Dictionary = {"m2": -2, "m1": -1, "p0": 0, "p1": 1}
	var roll: float = randf()
	var acc: float = 0.0
	var pick: int = 0
	for col: String in ["m2", "m1", "p0", "p1"]:
		var text: String = String(row.get(col, "-"))
		if not text.contains("%"):
			continue
		acc += DataDB.parse_amount(text, 0.0) / 100.0
		pick = offsets[col]
		if roll < acc:
			break
	var step: int = clampi(Grades.step(base) + pick, 0, Grades.step(cap))
	return Grades.from_step(step)


## 확률표 한 줄의 등급별 확률 {등급: 0~1} (인형뽑기 확률 보기). roll_grade와 같은 규칙
static func grade_odds(kind: String, base: String, cap: String) -> Dictionary:
	var row: Dictionary = DataDB.get_row("card_grade_rates", "kind", kind)
	var offsets: Dictionary = {"m2": -2, "m1": -1, "p0": 0, "p1": 1}
	var out: Dictionary = {}
	for col: String in offsets:
		var text: String = String(row.get(col, "-"))
		if text.contains("%"):
			var g: String = Grades.from_step(clampi(Grades.step(base) + int(offsets[col]), 0, Grades.step(cap)))
			out[g] = float(out.get(g, 0.0)) + DataDB.parse_amount(text, 0.0) / 100.0
	return out


static func _make(type: String, floor_num: int, grade: String) -> Dictionary:
	var c: Dictionary = {"type": type, "grade": grade, "count": 1}
	match type:
		"character":
			var cls: String = Collection.class_ids().pick_random()
			if randf() < float(_cfg()["class_char_chance"]):
				c["id"] = cls
			else:
				c["id"] = Collection.sub_of(cls)
				c["count"] = sub_copies()
		"equip":
			c["kind"] = Collection.reward_item_kind()
			if c["kind"] == "ring":
				c["element"] = DataDB.get_tuning()["ring"]["elements"].pick_random()
			c["count"] = equip_copies()
		"gold":
			var plan_type: String = FloorPlan.build(floor_num)["type"]
			var mult: float = float(_cfg()["boss_gold_mult"]) if plan_type in ["elite_boss", "midboss", "dragon_sub", "dragon"] else 1.0
			c["amount"] = roundi((float(_cfg()["gold_base"]) + float(_cfg()["gold_per_floor"]) * floor_num) * mult * Combat.difficulty_mult("gold_reward"))
			c["grade"] = "C"
		"char_pack", "equip_pack":
			c["size"] = pack_size(floor_num)
			c["grade"] = "C"
	return c


## 하위 캐릭터 카드 1장에 들어 있는 장 수 (난이도별, tuning char_draw.sub_copies → 없으면 cards.sub_copies)
static func sub_copies() -> int:
	var by: Dictionary = DataDB.get_tuning().get("char_draw", {}).get("sub_copies", {})
	return int(by.get(str(int(GameState.difficulty)), _cfg()["sub_copies"]))


## 장비 카드 1장에 들어 있는 같은 장비 장 수 (난이도별, tuning cards.equip_copies → 없으면 1)
static func equip_copies() -> int:
	var by: Variant = _cfg().get("equip_copies", 1)
	return maxi(1, int(by.get(str(int(GameState.difficulty)), 1)) if by is Dictionary else int(by))


static func _draw_cfg() -> Dictionary:
	return DataDB.get_tuning().get("char_draw", {})


## 이 층을 처음 깨면 캐릭터 뽑기가 있는지 (10층 단위)
static func has_char_draw(floor_num: int, first: bool) -> bool:
	var every: int = int(_draw_cfg().get("every", 0))
	return first and every > 0 and floor_num % every == 0


static func dragon_max(floor_num: int) -> String:
	return _caps(floor_num)["dragon_max"]


## 직업 캐릭터 캡슐의 등급 = 섹터 카드 등급 + 난이도별 확률표 (최고는 드래곤 층이면 dragon_max, 아니면 card_max)
static func draw_grade(floor_num: int) -> String:
	return _draw_grade(sector_grade(floor_num), _draw_cap(floor_num), _draw_rates())


static func _draw_cap(floor_num: int) -> String:
	return dragon_max(floor_num) if FloorPlan.build(floor_num)["type"] == "dragon" else card_max(floor_num)


static func _draw_rates() -> Array:
	return _draw_cfg().get("grade_rates", {}).get(str(int(GameState.difficulty)), [])


static func draw_grade_odds(floor_num: int) -> Dictionary:
	var out: Dictionary = {}
	for row: Array in _draw_rates():
		var g: String = Grades.from_step(clampi(Grades.step(sector_grade(floor_num)) + int(row[0]), 0, Grades.step(_draw_cap(floor_num))))
		out[g] = float(out.get(g, 0.0)) + float(row[1])
	return out


## 초보팩 (tuning starter_pack): 새 게임 튜토리얼 뒤 처음 로비에서 엶 (플래그 starter_pack = pending)
static func starter_pack_pending() -> bool:
	return bool(DataDB.get_tuning().get("starter_pack", {}).get("enabled", false)) \
			and GameState.get_flag("starter_pack") == "pending"


## 초보팩을 열어 바로 지급. 돌려줌: 보여 줄 카드 2장 [직업 캐릭터, 그 직업 무기 또는 방어구] (이미 열었으면 [])
##   직업 = 아직 없는 직업 중 무작위, 등급 = 1층 섹터 카드 등급. 캐릭터는 명단에 자리가 있으면 넣고 장비를 끼움
static func open_starter_pack() -> Array:
	if not starter_pack_pending():
		return []
	GameState.set_flag("starter_pack", "done")
	var cfg: Dictionary = DataDB.get_tuning()["starter_pack"]
	var tuning: Dictionary = DataDB.get_tuning()
	var owned: Array = []
	for c: Dictionary in GameState.profile.get("chars", []):
		owned.append(Collection.class_of(String(c["id"])))
	var pool: Array = Collection.class_ids().filter(func(id: String) -> bool: return not owned.has(id))
	if pool.is_empty():
		pool = Collection.class_ids().duplicate()
	var cls: String = String(pool.pick_random())
	var grade: String = sector_grade(1)
	var slot: String = String(cfg.get("slots", ["weapon", "armor"]).pick_random())
	var kind: String = String(tuning["class_" + slot][cls])
	var ch: Dictionary = Collection.add_char(cls, grade)
	var it: Dictionary = Collection.add_item(kind, grade)
	var roster: Array = GameState.profile["roster"]
	if bool(cfg.get("join_roster", true)) and roster.size() < int(tuning["party"]["max_members"]) 			and Collection.roster_same_char(int(ch["uid"]), roster) == 0:
		roster.append(ch["uid"])
	Collection.equip(int(ch["uid"]), int(it["uid"]))
	print("[CardRewards] 초보팩: %s %s + %s %s" % [cls, grade, kind, grade])
	return [{"type": "character", "id": cls, "grade": grade, "count": 1},
			{"type": "equip", "kind": kind, "grade": grade, "count": 1}]


## 뽑은 캐릭터의 처음 레벨: 다른 캐릭터 중 레벨 높은 5명 평균 × level_ratio (등급 레벨 상한까지)
static func _draw_level(c: Dictionary) -> void:
	var levels: Array[int] = []
	for o: Dictionary in GameState.profile.get("chars", []):
		if o != c:
			levels.append(int(o["level"]))
	if levels.is_empty():
		return
	levels.sort()
	levels.reverse()
	var top: Array[int] = levels.slice(0, 5)
	var total: int = 0
	for l: int in top:
		total += l
	var target: int = roundi(float(total) / float(top.size()) * float(_draw_cfg().get("level_ratio", 0.0)))
	c["level"] = clampi(target, 1, Grades.level_cap(c["grade"]))


## rates = [[기준에서 몇 단계, 확률], ...]
static func _draw_grade(base: String, cap: String, rates: Array) -> String:
	var r: float = randf()
	var off: int = 0
	for row: Array in rates:
		r -= float(row[1])
		off = int(row[0])
		if r <= 0.0:
			break
	return Grades.from_step(clampi(Grades.step(base) + off, 0, Grades.step(cap)))


static func pack_size(floor_num: int) -> String:
	for r: Array in _cfg()["pack_size_by_floor"]:
		if floor_num >= int(r[0]) and floor_num <= int(r[1]):
			return r[2]
	return "S"


## 카드 받기 → 보유에 더함. 가방(inventory_cap)이 차서 못 넣은 캐릭터·장비는 분해 금화로 바꿈.
## 돌려줌: 그렇게 바꾼 금화 (0 = 다 넣음)
static func grant(card: Dictionary) -> int:
	var p: Dictionary = GameState.profile
	var overflow_gold: int = 0
	match String(card["type"]):
		"character":
			for i: int in int(card.get("count", 1)):
				if Collection.inventory_full():
					overflow_gold += Grades.dismantle_gold(card["grade"])
				else:
					var c: Dictionary = Collection.add_char(card["id"], card["grade"])
					if bool(card.get("draw", false)):
						_draw_level(c)
		"equip":
			for i: int in int(card.get("count", 1)):
				if Collection.inventory_full():
					overflow_gold += Grades.dismantle_gold(card["grade"])
				else:
					Collection.add_item(card["kind"], card["grade"], card.get("element", ""))
		"item":
			Consumables.add(String(card["id"]), int(card.get("count", 1)))
		"gold":
			p["gold"] = int(p["gold"]) + int(card["amount"])
		"char_pack":
			p["packs"]["char_" + card["size"]] = int(p["packs"].get("char_" + card["size"], 0)) + 1
		"equip_pack":
			p["packs"]["equip_" + card["size"]] = int(p["packs"].get("equip_" + card["size"], 0)) + 1
	if overflow_gold > 0:
		p["gold"] = int(p["gold"]) + overflow_gold
		print("[CardRewards] 가방이 가득 차서 %s %s → 금화 %d" % [card["type"], card["grade"], overflow_gold])
	return overflow_gold


## 카드 설명 글 (화면 표시용)
static func describe(card: Dictionary) -> String:
	match String(card["type"]):
		"character":
			var s: String = Collection.char_name(card["id"])
			return s + (" ×%d" % int(card["count"]) if int(card["count"]) > 1 else "")
		"equip":
			var s: String = Collection.item_name({"kind": card["kind"], "element": card.get("element", "")})
			return s + (" ×%d" % int(card["count"]) if int(card.get("count", 1)) > 1 else "")
		"item":
			return Consumables.item_name(String(card["id"]))
		"gold":
			return TranslationServer.translate("UI_GOLD_AMOUNT") % int(card["amount"])
		"char_pack":
			return TranslationServer.translate("PACK_CHAR_" + String(card["size"]))
		"equip_pack":
			return TranslationServer.translate("PACK_EQUIP_" + String(card["size"]))
	return "?"
