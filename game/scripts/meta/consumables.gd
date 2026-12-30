class_name Consumables
extends RefCounted
## 소모품 (2026-12-08 사용자 요청): 강화석 확률 강화 + 하락 방지, 성장 아이템, 다음 층에 쓰는 사냥 아이템.
## 수치는 모두 xlsx 59~61 시트 → data/consumables.csv · enhance_rates.csv · consumable_rules.csv.
## 개수는 저장의 profile.materials[id] (망각의 성수와 같은 칸), 다음 층에 쓸 사냥 아이템은 profile.buffs.
## 강화석은 무기만, 등급 강화 상한 안에서 (경험치팩 강화와 같은 +단계를 올림).

const STONE: String = "enhance_stone"
const BLESSED: String = "blessed_stone"
const PROTECT: String = "protect_charm"
const HAMMER: String = "master_hammer"
const EXP_SCROLL: String = "exp_scroll"
const FUSION_CRYSTAL: String = "fusion_crystal"


# ---------------------------------------------------------------- 데이터

static func ids() -> Array[String]:
	var out: Array[String] = []
	for r: Dictionary in DataDB.get_table("consumables"):
		out.append(String(r["id"]))
	return out


static func row(id: String) -> Dictionary:
	for r: Dictionary in DataDB.get_table("consumables"):
		if String(r["id"]) == id:
			return r
	return {}


static func exists(id: String) -> bool:
	return not row(id).is_empty()


static func category(id: String) -> String:
	return String(row(id).get("category", ""))


static func value(id: String) -> float:
	return float(row(id).get("value", 0))


static func ids_of(cat: String) -> Array[String]:
	return ids().filter(func(i: String) -> bool: return category(i) == cat)


static func rule(item: String, default: float = 0.0) -> float:
	for r: Dictionary in DataDB.get_table("consumable_rules"):
		if String(r["item"]) == item:
			return float(r["value"])
	return default


## 아이콘 그림 경로 (tools/prepare_consumable_icons.py가 만듦)
static func icon_path(id: String) -> String:
	return HdArt.path("res://assets/consumables/item_%s.png" % id)


static func icon_texture(id: String) -> Texture2D:
	var path: String = icon_path(id)
	return load(path) as Texture2D if ResourceLoader.exists(path) else null


static func item_name(id: String) -> String:
	return TranslationServer.translate("ITEM_" + id.to_upper())


## 설명 글 (효과 값을 넣어 줌: %d는 정수, %s는 2·1.5 같은 배율)
static func item_desc(id: String) -> String:
	var t: String = TranslationServer.translate("ITEM_DESC_" + id.to_upper())
	var v: float = value(id)
	if t.contains("%d"):
		return t % roundi(v)
	if t.contains("%s"):
		return t % (str(roundi(v)) if is_equal_approx(v, roundf(v)) else str(v))
	return t


# ---------------------------------------------------------------- 개수 (profile.materials)

static func count(id: String) -> int:
	return int(GameState.profile.get("materials", {}).get(id, 0))


static func add(id: String, amount: int) -> void:
	var p: Dictionary = GameState.profile
	if not p.has("materials"):
		p["materials"] = {}
	p["materials"][id] = maxi(0, count(id) + amount)


## 가진 소모품 [{id, count}] (데이터 순서, 0개는 뺌)
static func owned() -> Array:
	var out: Array = []
	for id: String in ids():
		if count(id) > 0:
			out.append({"id": id, "count": count(id)})
	return out


# ---------------------------------------------------------------- 강화석 (무기, 확률)

## 지금 강화 단계에서 성공 확률 (0~1). 표에 없는 단계(+10 이상)는 마지막 행
static func success_rate(enh: int, blessed: bool = false) -> float:
	var r: Dictionary = _rate_row(enh)
	var s: float = float(r.get("success", 0)) / 100.0
	if blessed:
		s += value(BLESSED) / 100.0
	return clampf(s, 0.0, 1.0)


## 실패했을 때 한 단계 내려갈 확률 (0~1)
static func drop_rate(enh: int) -> float:
	return clampf(float(_rate_row(enh).get("drop", 0)) / 100.0, 0.0, 1.0)


static func _rate_row(enh: int) -> Dictionary:
	var rows: Array[Dictionary] = DataDB.get_table("enhance_rates")
	var best: Dictionary = {}
	for r: Dictionary in rows:
		if int(r["level"]) <= enh and (best.is_empty() or int(r["level"]) > int(best["level"])):
			best = r
	return best


## 강화석을 쓸 수 없는 이유 키 ("" = 쓸 수 있음)
static func enhance_reason(item: Dictionary, blessed: bool, protect: bool) -> String:
	if item.is_empty():
		return "ENH_PICK_WEAPON"
	if Collection.item_slot(String(item["kind"])) != "weapon":
		return "ENH_WEAPON_ONLY"
	if int(item["enh"]) >= Grades.enhance_cap(String(item["grade"])):
		return "ENH_AT_CAP"
	if count(BLESSED if blessed else STONE) <= 0:
		return "ENH_NO_STONE"
	if protect and count(PROTECT) <= 0:
		return "ENH_NO_PROTECT"
	return ""


## 강화석 1번. roll·drop_roll은 시험용 (음수면 무작위).
## 돌려줌: {ok, reason, result: "success"|"fail"|"drop"|"protected", enh}
static func try_enhance(item: Dictionary, blessed: bool = false, protect: bool = false,
		roll: float = -1.0, drop_roll: float = -1.0) -> Dictionary:
	var reason: String = enhance_reason(item, blessed, protect)
	if reason != "":
		return {"ok": false, "reason": reason, "result": "", "enh": int(item.get("enh", 0))}
	var enh: int = int(item["enh"])
	var rate: float = success_rate(enh, blessed)
	add(BLESSED if blessed else STONE, -1)
	if roll < 0.0:
		roll = randf()
	var result: String = ""
	if roll < rate:
		item["enh"] = enh + 1
		result = "success"
	else:
		if drop_roll < 0.0:
			drop_roll = randf()
		if drop_roll < drop_rate(enh) and enh > 0:
			if protect:
				add(PROTECT, -1)   # 하락을 막았을 때만 부적이 사라짐
				result = "protected"
			else:
				item["enh"] = enh - 1
				result = "drop"
		else:
			result = "fail"
	_fix_enh_exp(item)
	print("[Consumables] 강화 %s +%d → +%d (%s, 확률 %d%%%s)" % [item["kind"], enh, int(item["enh"]), result, roundi(rate * 100.0),
			", 축복" if blessed else ""])
	return {"ok": true, "reason": "", "result": result, "enh": int(item["enh"])}


## 강화 단계가 바뀌면 남은 강화 경험치가 상한·필요량을 넘지 않게
static func _fix_enh_exp(item: Dictionary) -> void:
	if int(item["enh"]) >= Grades.enhance_cap(String(item["grade"])):
		item["enh_exp"] = 0
	else:
		item["enh_exp"] = mini(int(item.get("enh_exp", 0)), Collection.enhance_need(item) - 1)


# ---------------------------------------------------------------- 성장 아이템

## 장인의 망치: 아무 장비나 강화 +1 확정. 돌려줌: 이유 키 ("" = 성공)
static func use_hammer(item: Dictionary) -> String:
	if item.is_empty():
		return "ENH_PICK_EQUIP"
	if count(HAMMER) <= 0:
		return "ITEM_NONE_LEFT"
	if int(item["enh"]) >= Grades.enhance_cap(String(item["grade"])):
		return "ENH_AT_CAP"
	add(HAMMER, -1)
	item["enh"] = int(item["enh"]) + int(value(HAMMER))
	item["enh"] = mini(int(item["enh"]), Grades.enhance_cap(String(item["grade"])))
	_fix_enh_exp(item)
	return ""


## 성장의 두루마리: 레벨 +1 (등급 상한까지). 돌려줌: 이유 키
static func use_exp_scroll(c: Dictionary) -> String:
	if c.is_empty():
		return "ITEM_PICK_CHAR"
	if count(EXP_SCROLL) <= 0:
		return "ITEM_NONE_LEFT"
	var cap: int = Grades.level_cap(String(c["grade"]))
	if int(c["level"]) >= cap:
		return "ITEM_LEVEL_CAP"
	add(EXP_SCROLL, -1)
	c["level"] = mini(cap, int(c["level"]) + int(value(EXP_SCROLL)))
	c["exp"] = mini(int(c["exp"]), Collection.level_need(int(c["level"])) - 1) if int(c["level"]) < cap else 0
	return ""


## 합성 결정: 같은 캐릭터 재료 N장만큼 합성치. 돌려줌: {reason, grade_up, star_up}
static func use_fusion_crystal(c: Dictionary) -> Dictionary:
	if c.is_empty():
		return {"reason": "ITEM_PICK_CHAR", "grade_up": false, "star_up": false}
	if count(FUSION_CRYSTAL) <= 0:
		return {"reason": "ITEM_NONE_LEFT", "grade_up": false, "star_up": false}
	var cap: String = Fusion.cap_reason(c)
	if cap != "":
		return {"reason": cap, "grade_up": false, "star_up": false}
	add(FUSION_CRYSTAL, -1)
	var gain: float = Fusion.grade_rate(c) * value(FUSION_CRYSTAL)
	c["fusion"] = float(c["fusion"]) + gain
	var up: bool = false
	var star: bool = false
	if float(c["fusion"]) >= 0.999:
		if Grades.is_max(String(c["grade"])):
			c["stars"] = int(c.get("stars", 0)) + 1
			star = true
		else:
			c["grade"] = Grades.from_step(Grades.step(String(c["grade"])) + 1)
		c["fusion"] = 0.0
		up = true
	return {"reason": "", "grade_up": up, "star_up": star}


# ---------------------------------------------------------------- 사냥 아이템 (다음 층 한 번)

## 다음 층에 쓸 사냥 아이템 id 목록
static func pending_buffs() -> Array:
	return GameState.profile.get("buffs", [])


static func is_pending(id: String) -> bool:
	return pending_buffs().has(id)


## 다음 층에 쓰기로 함 (개수는 이때 빠짐). 돌려줌: 이유 키
static func activate(id: String) -> String:
	if category(id) != "hunt":
		return "ITEM_NOT_HUNT"
	if is_pending(id):
		return "ITEM_ALREADY_READY"
	if count(id) <= 0:
		return "ITEM_NONE_LEFT"
	if pending_buffs().size() >= int(rule("hunt_per_floor", 3)):
		return "ITEM_HUNT_FULL"
	add(id, -1)
	if not GameState.profile.has("buffs"):
		GameState.profile["buffs"] = []
	GameState.profile["buffs"].append(id)
	return ""


## 쓰기로 한 것을 취소 (개수를 돌려줌)
static func deactivate(id: String) -> bool:
	if not is_pending(id):
		return false
	GameState.profile["buffs"].erase(id)
	add(id, 1)
	return true


## 층에 들어갈 때 한 번: 쓰기로 한 사냥 아이템을 가져가고 목록을 비움. 돌려줌: {id: 효과 값}
static func take_buffs() -> Dictionary:
	var out: Dictionary = {}
	if not GameState.has_profile():
		return out
	for id: Variant in pending_buffs():
		if category(String(id)) == "hunt":
			out[String(id)] = value(String(id))
	GameState.profile["buffs"] = []
	return out


# ---------------------------------------------------------------- 사냥 드롭

## 드롭 확률 (0~1). source = monster | elite | boss | crate | crate_iron | crate_gold
static func drop_chance(source: String, luck_mult: float = 1.0) -> float:
	return clampf(rule("drop_" + source, 0.0) / 100.0 * luck_mult, 0.0, 1.0)


## 사냥 가중치로 하나 고름
static func pick_weighted(weight_col: String) -> String:
	var total: float = 0.0
	for r: Dictionary in DataDB.get_table("consumables"):
		total += float(r.get(weight_col, 0))
	if total <= 0.0:
		return ""
	var roll: float = randf() * total
	for r: Dictionary in DataDB.get_table("consumables"):
		roll -= float(r.get(weight_col, 0))
		if roll <= 0.0 and float(r.get(weight_col, 0)) > 0.0:
			return String(r["id"])
	return ""


## 드롭 굴리기. 나오면 개수를 더하고 id를 돌려줌 ("" = 안 나옴). roll은 시험용
static func roll_drop(source: String, luck_mult: float = 1.0, roll: float = -1.0) -> String:
	if roll < 0.0:
		roll = randf()
	if roll >= drop_chance(source, luck_mult):
		return ""
	var id: String = pick_weighted("drop_weight")
	if id != "" and GameState.has_profile():
		add(id, 1)
	return id


# ---------------------------------------------------------------- 상점 (아이템 칸)

static func price(id: String) -> int:
	var sector: int = Shop.sector()
	return roundi(float(row(id).get("price", 0)) * (1.0 + rule("price_sector_mult", 0.5) * float(sector - 1)))


## 상점 아이템 진열 새로 만들기: 강화석 칸 1 + 무작위 칸 (상점 가중치)
static func refresh_stock() -> void:
	if not GameState.profile.has("shop"):
		return
	var stock: Array = [{"id": STONE, "left": int(rule("shop_stone_count", 5))}]
	var used: Array = [STONE]
	for i: int in int(rule("shop_slots", 4)):
		var id: String = ""
		for tries: int in 20:
			id = pick_weighted("shop_weight")
			if not used.has(id):
				break
		if id == "" or used.has(id):
			continue
		used.append(id)
		stock.append({"id": id, "left": int(rule("shop_slot_count", 2))})
	GameState.profile["shop"]["items"] = stock


static func stock() -> Array:
	return GameState.profile.get("shop", {}).get("items", [])


## 돌려줌: 이유 키 ("" = 성공)
static func buy(index: int) -> String:
	var s: Array = stock()
	if not Shop.is_open():
		return "SHOP_LOCKED"
	if index < 0 or index >= s.size() or int(s[index]["left"]) <= 0:
		return "SHOP_SOLD_OUT"
	var id: String = String(s[index]["id"])
	if int(GameState.profile["gold"]) < price(id):
		return "SHOP_NO_GOLD"
	GameState.profile["gold"] = int(GameState.profile["gold"]) - price(id)
	s[index]["left"] = int(s[index]["left"]) - 1
	add(id, 1)
	return ""


## 층을 깰 때마다 아이템 진열이 바뀜 (상점이 열려 있을 때)
static func on_floor_cleared() -> void:
	if Shop.is_open():
		refresh_stock()


# ---------------------------------------------------------------- 저장 검사

## 불러온 저장: 모르는 사냥 아이템·겹친 것은 빼고 개수로 돌려줌. 고친 곳 수
static func sanitize(data: Dictionary) -> int:
	var fixes: int = 0
	var seen: Array = []
	var keep: Array = []
	for id: Variant in data.get("buffs", []):
		if not (id is String) or category(String(id)) != "hunt" or seen.has(id):
			fixes += 1
			continue
		seen.append(id)
		keep.append(id)
	data["buffs"] = keep
	var shop: Dictionary = data.get("shop", {})
	if shop.has("items"):
		var ok: Array = []
		for e: Variant in shop["items"]:
			if e is Dictionary and exists(String((e as Dictionary).get("id", ""))) and (e as Dictionary).has("left"):
				e["left"] = maxi(0, int(e["left"]))
				ok.append(e)
			else:
				fixes += 1
		shop["items"] = ok
	return fixes
