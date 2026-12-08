class_name Shop
extends RefCounted
## 상점 (기획서 3-3). 10층 단위 보스(중간보스·드래곤)를 처음 잡을 때마다 한 단계 열리고 진열이 바뀜.
## 직접 구매 6칸(직업 캐릭터 2, 하위 캐릭터 1, 장비 3), 지금 섹터의 카드 등급 이하만.
## 랜덤 1회(300 × 섹터 번호), 랜덤 10연(1회 × 9, 섹터 카드 등급 이상 1장 확정). 현금 결제 없음, 금화만.
## 도전 조건 보장(7단계 마무리 점검): 다음 드래곤의 도전 조건 직업 칸을 가진 캐릭터로 못 채우면, 진열의 직업 캐릭터 한 칸을
## 그 직업(섹터 최고 등급)으로 바꿔 둠 — 필요한 직업 카드가 안 나와 운에 막히지 않게 (ensure_needed).


static func tier() -> int:
	return int(GameState.profile.get("shop", {}).get("tier", 0))


static func is_open() -> bool:
	return tier() > 0


static func sector() -> int:
	return FloorPlan.sector_of(maxi(1, int(GameState.profile.get("highest", 1))))


static func _price_row(method: String) -> Dictionary:
	return DataDB.get_row("shop", "method", method)


static func direct_price(grade: String, sub: bool) -> int:
	var prices: Dictionary = DataDB.parse_grade_prices(_price_row("direct").get("price", ""))
	var p: int = int(prices.get(grade, 999999))
	return p / 2 if sub else p


static func random1_price() -> int:
	return int(DataDB.parse_amount(_price_row("random1").get("price", "300"), 300)) * sector()


static func random10_price() -> int:
	# "1회 가격 × 9 (1회분 할인)" 에서 × 뒤 숫자
	var m: RegExMatch = RegEx.create_from_string("×\\s*([0-9]+)").search(_price_row("random10").get("price", "× 9"))
	return random1_price() * (int(m.get_string(1)) if m != null else 9)


static func on_floor_first_clear(floor_num: int) -> void:
	# JSON 숫자는 실수로 읽혀서 정수와 직접 비교
	# 단계 = unlock_floors에서 몇 번째 층인지 (어려움은 처음부터 1단계라 10층에서는 진열만 새로 바뀜)
	var floors: Array = DataDB.get_tuning()["shop"]["unlock_floors"]
	for i: int in floors.size():
		if int(floors[i]) == floor_num:
			GameState.profile["shop"]["tier"] = maxi(tier(), i + 1)
			refresh_stock()
			print("[Shop] %d단계 열림" % tier())


## 진열 새로 만들기 (등급은 섹터 카드 등급 이하)
static func refresh_stock() -> void:
	var slots: Dictionary = DataDB.get_tuning()["shop"]["slots"]
	var top: String = CardRewards.sector_grade(maxi(1, int(GameState.profile.get("highest", 1))))
	var stock: Array = []
	var classes: Array[String] = Collection.class_ids()
	classes.shuffle()
	for i: int in int(slots["class"]):
		stock.append({"type": "character", "id": classes[i % classes.size()], "grade": _grade_upto(top), "count": 1, "sold": false})
	for i: int in int(slots["sub"]):
		stock.append({"type": "character", "id": Collection.sub_of(classes.pick_random()), "grade": _grade_upto(top),
				"count": CardRewards.sub_copies(), "sold": false})
	for i: int in int(slots["equip"]):
		var kind: String = Collection.reward_item_kind()
		var e: Dictionary = {"type": "equip", "kind": kind, "grade": _grade_upto(top), "count": 1, "sold": false}
		if kind == "ring":
			e["element"] = DataDB.get_tuning()["ring"]["elements"].pick_random()
		stock.append(e)
	for e: Dictionary in stock:
		e["price"] = direct_price(e["grade"], e["type"] == "character" and Collection.is_sub(e["id"]))
	GameState.profile["shop"]["stock"] = stock
	Consumables.refresh_stock()   # 소모품 칸 (강화석 + 무작위)
	ensure_needed(next_dragon_floor())


## 지금 가장 높은 층 다음에 오는 드래곤 층 (20, 40, …)
static func next_dragon_floor() -> int:
	var f: int = int(GameState.profile.get("highest", 0)) + 1
	return int(ceil(float(f) / 20.0)) * 20


## 가진 캐릭터 전부를 DifficultyRules.check용 목록으로
static func _owned_members() -> Array:
	var out: Array = []
	for c: Dictionary in GameState.profile.get("chars", []):
		out.append({"class": Collection.class_of(c["id"]), "grade": c["grade"], "sub": Collection.is_sub(c["id"])})
	return out


## 그 드래곤의 도전 조건을 가진 캐릭터로 못 채우면 진열의 직업 캐릭터 한 칸을 바꿈. 바꿨으면 true
##   - 직업 칸 미달: 그 직업 (섹터 카드 등급). 그 직업은 가졌는데 등급이 모자라면 (guarantee_grade) 그 직업을 조건 등급으로
##   - 직업 칸은 채웠고 등급 칸(예: "A 2명")만 미달 (tuning shop.guarantee_grade, 2026-12-01 어려움 40층 막힘):
##     가진 직업 캐릭터 중 그 등급에 가장 가까운 캐릭터와 같은 직업을 조건 등급으로 (드래곤 카드 최고 등급까지)
static func ensure_needed(dragon_floor: int) -> bool:
	if not is_open() or not GameState.profile.has("shop"):
		return false
	var c: Dictionary = DifficultyRules.check(dragon_floor, _owned_members())
	if not c["has_req"] or c["all_ok"]:
		return false
	var top: String = CardRewards.sector_grade(maxi(1, int(GameState.profile.get("highest", 1))))
	var want: Dictionary = {}   # {ids: 진열할 직업 후보, grade}
	if not c["class_ok"]:
		for s: Dictionary in c["slots"]:
			if not s["met"] and not s["classes"].is_empty():
				want = {"ids": s["classes"], "grade": top, "min": "C"}
				# 그 직업은 있는데 등급이 모자라면(예: 어려움 20층 '화염 직업 A'에 매직 유저 B) 그 직업을 조건 등급으로
				var g_need: int = mini(Grades.step(s["grade"]) if Grades.ORDER.has(String(s["grade"])) else -1,
						Grades.step(CardRewards._caps(dragon_floor)["dragon_max"]))
				if _guarantee_grade() and g_need > Grades.step(top):
					var owned_ids: Array = []
					for ch: Dictionary in GameState.profile.get("chars", []):
						if s["classes"].has(String(ch["id"])) and not owned_ids.has(String(ch["id"])):
							owned_ids.append(String(ch["id"]))
					if not owned_ids.is_empty():
						want = {"ids": owned_ids, "grade": Grades.from_step(g_need)}
				break
	elif _guarantee_grade():
		want = _grade_want(c["slots"], dragon_floor)
	if want.is_empty():
		return false
	var st: Array = stock()
	var slot: int = -1
	for i: int in st.size():
		var e: Dictionary = st[i]
		if e["type"] != "character" or Collection.is_sub(String(e["id"])):
			continue
		if not e["sold"] and want["ids"].has(String(e["id"])) and Grades.step(e["grade"]) >= Grades.step(String(want.get("min", want["grade"]))):
			return false   # 이미 진열돼 있음
		if slot < 0:
			slot = i
	if slot < 0:
		return false
	var id: String = String(want["ids"].pick_random())
	var g: String = String(want["grade"])
	st[slot] = {"type": "character", "id": id, "grade": g, "count": 1, "sold": false, "price": direct_price(g, false), "guarantee": true}
	print("[Shop] 도전 조건 보장: %s %s 진열 (%d층)" % [id, g, dragon_floor])
	return true


static func _guarantee_grade() -> bool:
	var by: Variant = DataDB.get_tuning()["shop"].get("guarantee_grade", false)
	return bool(by.get(str(int(GameState.difficulty)), false) if by is Dictionary else by)


## 등급 칸 미달일 때 진열할 것: 못 채운 칸 중 가장 높은 등급, 그 등급 아래인 직업 캐릭터 중 가장 높은 캐릭터의 직업
static func _grade_want(slots: Array, dragon_floor: int) -> Dictionary:
	var need_step: int = -1
	for s: Dictionary in slots:
		if not s["met"] and s["classes"].is_empty() and String(s["grade"]) != "" and Grades.ORDER.has(String(s["grade"])):
			need_step = maxi(need_step, Grades.step(s["grade"]))
	if need_step < 0:
		return {}
	need_step = mini(need_step, Grades.step(CardRewards._caps(dragon_floor)["dragon_max"]))
	var best: Dictionary = {}
	for ch: Dictionary in GameState.profile.get("chars", []):
		if Collection.is_sub(String(ch["id"])) or Grades.step(ch["grade"]) >= need_step:
			continue
		if best.is_empty() or Grades.step(ch["grade"]) > Grades.step(best["grade"]):
			best = ch
	var ids: Array = [String(best["id"])] if not best.is_empty() else Collection.class_ids()
	return {"ids": ids, "grade": Grades.from_step(need_step)}


static func _grade_upto(top: String) -> String:
	return Grades.from_step(randi_range(0, Grades.step(top)))


static func stock() -> Array:
	return GameState.profile.get("shop", {}).get("stock", [])


## 돌려줌: 실패 이유 키 ("" = 성공)
static func buy(index: int) -> String:
	var s: Array = stock()
	if index < 0 or index >= s.size() or s[index]["sold"]:
		return "SHOP_SOLD_OUT"
	if int(GameState.profile["gold"]) < int(s[index]["price"]):
		return "SHOP_NO_GOLD"
	if Collection.inventory_full():
		return "SHOP_BAG_FULL"
	GameState.profile["gold"] = int(GameState.profile["gold"]) - int(s[index]["price"])
	var card: Dictionary = s[index].duplicate()
	# 직업 캐릭터는 캐릭터 뽑기처럼 처음 레벨을 파티에 맞춤 (tuning shop.level_match)
	if card["type"] == "character" and not Collection.is_sub(String(card["id"])) and bool(DataDB.get_tuning()["shop"].get("level_match", false)):
		card["draw"] = true
	CardRewards.grant(card)
	s[index]["sold"] = true
	return ""


## 랜덤 뽑기 (금화). 돌려줌: {error, cards}
static func draw(times: int) -> Dictionary:
	var price: int = random10_price() if times == 10 else random1_price()
	if int(GameState.profile["gold"]) < price:
		return {"error": "SHOP_NO_GOLD", "cards": []}
	if Collection.inventory_count() + times > int(DataDB.get_tuning()["progression"]["inventory_cap"]):
		return {"error": "SHOP_BAG_FULL", "cards": []}
	GameState.profile["gold"] = int(GameState.profile["gold"]) - price
	var floor_num: int = maxi(1, int(GameState.profile.get("highest", 1)))
	var base: String = CardRewards.sector_grade(floor_num)
	var cap: String = CardRewards.card_max(floor_num)
	var cards: Array = []
	for i: int in times:
		var type: String = "character" if randf() < 0.5 else "equip"
		var card: Dictionary = CardRewards._make(type, floor_num, CardRewards.roll_grade("normal", base, cap))
		if type == "equip":
			card["count"] = 1   # 장비 여러 장(equip_copies)은 층 카드만
		cards.append(card)
	if times == 10:
		# 섹터 카드 등급 이상 1장 확정
		var ok: bool = false
		for c: Dictionary in cards:
			if Grades.step(c["grade"]) >= Grades.step(base):
				ok = true
		if not ok:
			cards[0]["grade"] = base
	for c: Dictionary in cards:
		CardRewards.grant(c)
	return {"error": "", "cards": cards}
