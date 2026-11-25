class_name Shop
extends RefCounted
## 상점 (기획서 3-3). 10층 단위 보스(중간보스·드래곤)를 처음 잡을 때마다 한 단계 열리고 진열이 바뀜.
## 직접 구매 6칸(직업 캐릭터 2, 하위 캐릭터 1, 장비 3), 지금 섹터의 카드 등급 이하만.
## 랜덤 1회(300 × 섹터 번호), 랜덤 10연(1회 × 9, 섹터 카드 등급 이상 1장 확정). 현금 결제 없음, 금화만.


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
	var unlock: bool = false
	for f: Variant in DataDB.get_tuning()["shop"]["unlock_floors"]:
		if int(f) == floor_num:
			unlock = true
	if unlock:
		GameState.profile["shop"]["tier"] = tier() + 1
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
				"count": int(DataDB.get_tuning()["cards"]["sub_copies"]), "sold": false})
	for i: int in int(slots["equip"]):
		var kind: String = Collection.item_kinds().pick_random()
		var e: Dictionary = {"type": "equip", "kind": kind, "grade": _grade_upto(top), "count": 1, "sold": false}
		if kind == "ring":
			e["element"] = DataDB.get_tuning()["ring"]["elements"].pick_random()
		stock.append(e)
	for e: Dictionary in stock:
		e["price"] = direct_price(e["grade"], e["type"] == "character" and Collection.is_sub(e["id"]))
	GameState.profile["shop"]["stock"] = stock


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
	CardRewards.grant(s[index])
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
	var cap: String = DataDB.get_row("card_grade_caps", "sector_grade", base).get("card_max", "B")
	var cards: Array = []
	for i: int in times:
		var type: String = "character" if randf() < 0.5 else "equip"
		cards.append(CardRewards._make(type, floor_num, CardRewards.roll_grade("normal", base, cap)))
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
