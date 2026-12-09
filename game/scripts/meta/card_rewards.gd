class_name CardRewards
extends RefCounted
## 층 클리어 카드 보상 (기획서 3-1, 3-2).
## 카드 3장 중 1장 (드래곤 처음 클리어는 2장, 그중 1장은 파티 평균 등급 +1 확정).
## 등급 확률: data/card_grade_rates.csv / 최고 등급: data/card_grade_caps.csv / 종류 비율: tuning cards.
##
## 카드 = {type: character|equip|gold|char_pack|equip_pack, id, kind, element, grade, count, amount, size}
## 캐릭터 얻는 방식 (2026-11-30 사용자 결정): 층 카드의 캐릭터는 하위 캐릭터만. 직업 캐릭터는
## 10층 단위 층을 처음 깰 때 '캐릭터 뽑기'(char_draw)로 — 서로 다른 직업 카드 여러 장 중 1장. 장 수·등급은 난이도별 (tuning char_draw)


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


## 층 유형 → 확률표 종류 (처음 클리어한 보스 층만 보스 확률)
static func _rate_kind(plan_type: String, first: bool) -> String:
	if first and plan_type in ["elite_boss", "midboss", "dragon_sub"]:
		return plan_type
	return "normal"


## 카드 만들기. 돌려줌: {cards: [...], picks: 고를 수}
static func roll(floor_num: int, plan_type: String, first: bool) -> Dictionary:
	var caps: Dictionary = _caps(floor_num)
	var cards: Array = []
	var picks: int = 1
	var rate_kind: String = _rate_kind(plan_type, first)
	var base: String = caps["sector_grade"] if rate_kind == "normal" else Collection.party_avg_grade()
	var cap: String = caps["card_max"]
	if first and plan_type == "dragon":
		picks = 2
		var party: String = Collection.party_avg_grade()
		cards.append(_make("equip", floor_num, roll_grade("dragon_1", party, caps["dragon_max"])))
		cards.append(_make("character", floor_num, roll_grade("dragon_2", party, cap)))
		cards.append(_make(_random_type(), floor_num, roll_grade("dragon_2", party, cap)))
	elif first:
		cards.append(_make("equip", floor_num, roll_grade(rate_kind, base, cap)))
		cards.append(_make("character", floor_num, roll_grade(rate_kind, base, cap)))
		cards.append(_make(_random_type(), floor_num, roll_grade(rate_kind, base, cap)))
	else:
		var first_type: String = "character" if randf() < float(_cfg()["repeat_first_char_chance"]) else "equip"
		cards.append(_make(first_type, floor_num, roll_grade("normal", caps["sector_grade"], cap)))
		for i: int in 2:
			var t: String = "gold" if randf() < 0.5 else ("char_pack" if randf() < 0.5 else "equip_pack")
			cards.append(_make(t, floor_num, "C"))
	return {"cards": cards, "picks": picks}


static func _random_type() -> String:
	var w: Dictionary = _cfg()["random_weights"]
	var total: float = 0.0
	for k: String in w:
		total += float(w[k])
	var r: float = randf() * total
	for k: String in w:
		r -= float(w[k])
		if r <= 0.0:
			return k
	return "gold"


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


## 캐릭터 뽑기 카드: 서로 다른 직업 캐릭터 n장 (아직 없는 직업이 먼저 나올 확률이 높음).
## 등급 = 섹터 카드 등급 + 난이도별 확률표 (최고는 드래곤 층이면 dragon_max, 아니면 card_max)
static func char_draw(floor_num: int) -> Array:
	var cfg: Dictionary = _draw_cfg()
	var d: String = str(int(GameState.difficulty))
	var n: int = int(cfg.get("choices", {}).get(d, 3))
	var caps: Dictionary = _caps(floor_num)
	var cap: String = caps["dragon_max"] if FloorPlan.build(floor_num)["type"] == "dragon" else caps["card_max"]
	var owned: Dictionary = {}
	for c: Dictionary in GameState.profile.get("chars", []):
		owned[String(c["id"])] = true
	var pool: Array = Collection.class_ids().duplicate()
	var out: Array = []
	var new_weight: float = float(cfg.get("new_class_weight", 2.0))
	var rates: Array = cfg.get("grade_rates", {}).get(d, [])
	# 조건 직업 보장: 다음 드래곤의 도전 조건 직업 칸을 아직 못 채웠으면 그 직업 1장을 먼저 넣음
	var guarantee: Variant = cfg.get("guarantee_needed", false)
	if bool(guarantee.get(d, false) if guarantee is Dictionary else guarantee):
		var need: Array = _needed_classes(int(ceil(float(floor_num + 1) / 20.0)) * 20)
		if not need.is_empty():
			var id: String = String(need.pick_random())
			pool.erase(id)
			out.append({"type": "character", "id": id, "grade": _draw_grade(caps["sector_grade"], cap, rates), "count": 1, "draw": true})
	while out.size() < n and not pool.is_empty():
		var total: float = 0.0
		for id: String in pool:
			total += new_weight if not owned.has(id) else 1.0
		var r: float = randf() * total
		var pick: String = pool[0]
		for id: String in pool:
			r -= new_weight if not owned.has(id) else 1.0
			if r <= 0.0:
				pick = id
				break
		pool.erase(pick)
		out.append({"type": "character", "id": pick, "grade": _draw_grade(caps["sector_grade"], cap, rates), "count": 1, "draw": true})
	out.shuffle()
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


## 그 드래곤의 도전 조건에서 아직 못 채운 직업 칸의 직업 목록 (다 채웠거나 조건이 없으면 [])
static func _needed_classes(dragon_floor: int) -> Array:
	var c: Dictionary = DifficultyRules.check(dragon_floor, Shop._owned_members())
	if not c["has_req"]:
		return []
	for s: Dictionary in c["slots"]:
		if not s["met"] and not s["classes"].is_empty():
			return s["classes"]
	return []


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


## 자동 반복 중 카드 고르기 (기획서 3-5: 캐릭터 우선 / 장비 우선 / 금화 우선)
static func auto_pick(cards: Array, order: String) -> int:
	var prefer: Array = {"character": ["character", "equip", "gold"], "equip": ["equip", "character", "gold"],
			"gold": ["gold", "equip", "character"]}.get(order, ["character"])
	for t: String in prefer:
		var best: int = -1
		for i: int in cards.size():
			if cards[i]["type"] == t and (best < 0 or Grades.step(cards[i]["grade"]) > Grades.step(cards[best]["grade"])):
				best = i
		if best >= 0:
			return best
	return 0


## 카드 설명 글 (화면 표시용)
static func describe(card: Dictionary) -> String:
	match String(card["type"]):
		"character":
			var s: String = Collection.char_name(card["id"])
			return s + (" ×%d" % int(card["count"]) if int(card["count"]) > 1 else "")
		"equip":
			var s: String = Collection.item_name({"kind": card["kind"], "element": card.get("element", "")})
			return s + (" ×%d" % int(card["count"]) if int(card.get("count", 1)) > 1 else "")
		"gold":
			return TranslationServer.translate("UI_GOLD_AMOUNT") % int(card["amount"])
		"char_pack":
			return TranslationServer.translate("PACK_CHAR_" + String(card["size"]))
		"equip_pack":
			return TranslationServer.translate("PACK_EQUIP_" + String(card["size"]))
	return "?"
