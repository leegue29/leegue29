class_name Mythic
extends RefCounted
## 신화 세트 (기획서 6-2, 8-2).
## 드래곤을 다시 잡으면 그 드래곤 세트 조각이 나옴 (개수는 난이도별 tuning mythic.shard_drop, 없으면 data/difficulty_combat.csv mythic_set_pieces).
## 조각 craft_cost(세트)개로 자기 직업용 1부위(무기·방어구·반지)를 만듦. 만든 장비는 신화(SSS) 등급 + set 표시.
## 같은 세트를 2부위 끼면 그 드래곤 속성 저항, 3부위면 세트 고유 효과 (tuning mythic.sets[*].on_hit).

const SLOTS: Array[String] = ["weapon", "armor", "ring"]


static func cfg() -> Dictionary:
	return DataDB.get_tuning()["mythic"]


static func set_ids() -> Array[String]:
	var out: Array[String] = []
	for k: String in cfg()["sets"]:
		out.append(k)
	return out


## 이 층 드래곤의 세트 id ("" = 드래곤 층 아님)
static func set_of_floor(floor_num: int) -> String:
	for k: String in cfg()["sets"]:
		if int(cfg()["sets"][k]["floor"]) == floor_num:
			return k
	return ""


static func set_floor(set_id: String) -> int:
	return int(cfg()["sets"].get(set_id, {}).get("floor", 0))


## 세트 드래곤의 속성 (data/dragons.csv element, "a|b"일 수 있음)
static func set_element(set_id: String) -> String:
	for row: Dictionary in DataDB.get_table("dragons"):
		if int(row.get("floor", 0)) == set_floor(set_id):
			return String(row.get("element", ""))
	return ""


## 지금 게임에 있는 층(max_floor)까지의 세트만
static func available_sets() -> Array[String]:
	var max_floor: int = int(DataDB.get_tuning()["floors"].get("max_floor", 20))
	var out: Array[String] = []
	for k: String in set_ids():
		if set_floor(k) <= max_floor:
			out.append(k)
	return out


# ---------------------------------------------------------------- 조각

static func shards(set_id: String) -> int:
	return int(GameState.profile.get("shards", {}).get(set_id, 0))


static func add_shards(set_id: String, amount: int) -> void:
	var p: Dictionary = GameState.profile
	if not p.has("shards"):
		p["shards"] = {}
	p["shards"][set_id] = shards(set_id) + amount


## 지금 난이도의 조각 개수 범위: "1~3개" → (1, 3), "없음" → (0, 0)
static func shard_range() -> Vector2i:
	var drop: Dictionary = cfg().get("shard_drop", {})
	var key: String = str(int(GameState.difficulty))
	if drop.has(key):
		return Vector2i(int(drop[key][0]), int(drop[key][1]))
	var m: RegExMatch = RegEx.create_from_string("([0-9]+)\\s*~\\s*([0-9]+)").search(DifficultyRules.text("mythic_set_pieces"))
	if m == null:
		return Vector2i.ZERO
	return Vector2i(int(m.get_string(1)), int(m.get_string(2)))


## 드래곤 재도전 클리어 때 부름. 돌려줌: {set, amount} (조각이 없으면 빈 Dictionary)
static func roll_shards(floor_num: int) -> Dictionary:
	var set_id: String = set_of_floor(floor_num)
	var r: Vector2i = shard_range()
	if set_id == "" or r.y <= 0:
		return {}
	var amount: int = randi_range(r.x, r.y)
	add_shards(set_id, amount)
	return {"set": set_id, "amount": amount}


# ---------------------------------------------------------------- 만들기

## 1부위 만드는 데 드는 조각 수: 층이 높은 세트일수록 많음 (tuning mythic.shard_cost, 20층 10 · 60층 20 · 100층부터 30)
static func craft_cost(set_id: String) -> int:
	var c: Dictionary = cfg()["shard_cost"]
	var n: float = float(c["base"]) + float(set_floor(set_id) - int(c["base_floor"])) * float(c["per_floor"])
	return clampi(roundi(n), int(c["min"]), int(c["max"]))


## 이 직업·칸의 장비 종류 (무기·방어구는 직업 전용, 반지는 공용)
static func kind_for(class_id: String, slot: String) -> String:
	var t: Dictionary = DataDB.get_tuning()
	match slot:
		"weapon":
			return String(t["class_weapon"].get(class_id, ""))
		"armor":
			return String(t["class_armor"].get(class_id, ""))
	return "ring"


## 만들 수 있는지: "" = 가능, 아니면 이유 번역 키
static func craft_block(set_id: String) -> String:
	if shards(set_id) < craft_cost(set_id):
		return "MYTHIC_NO_SHARDS"
	if Collection.inventory_full():
		return "MYTHIC_BAG_FULL"
	return ""


## 조각을 써서 1부위 만들기. 돌려줌: 새 장비 (못 만들면 빈 Dictionary)
static func craft(set_id: String, class_id: String, slot: String) -> Dictionary:
	if craft_block(set_id) != "" or not cfg()["sets"].has(set_id):
		return {}
	var kind: String = kind_for(class_id, slot)
	if kind == "":
		return {}
	add_shards(set_id, -craft_cost(set_id))
	var element: String = String(cfg()["sets"][set_id].get("ring_element", "")) if slot == "ring" else ""
	return Collection.add_item(kind, String(cfg()["craft_grade"]), element, set_id)


# ---------------------------------------------------------------- 세트 효과

## build(Collection.member_build) 장비의 세트별 개수
## 캐릭터가 지금 낀 장비의 세트별 부위 수. slot·item을 주면 그 칸을 item으로 바꿨다고 보고 셈 (장비 고르기 미리 보기)
static func worn_counts(char_uid: int, slot: String = "", item: Dictionary = {}) -> Dictionary:
	var build: Dictionary = {}
	for sl: String in SLOTS:
		var it: Dictionary = item if sl == slot else Collection.equipped(char_uid, sl)
		if not it.is_empty():
			build[sl] = it
	return set_counts(build)


## 세트 효과가 몇 개 켜졌는지 (2부위 저항 1 + 3부위 고유 효과 1)
static func set_power(counts: Dictionary) -> int:
	var n: int = 0
	for s: String in counts:
		n += (1 if int(counts[s]) >= 2 else 0) + (1 if int(counts[s]) >= 3 else 0)
	return n


## 세트 효과가 켜지는 부위 수 (2부위부터)
static func min_pieces() -> int:
	return 2


static func set_counts(build: Dictionary) -> Dictionary:
	var counts: Dictionary = {}
	for slot: String in SLOTS:
		if build.has(slot):
			var s: String = String(build[slot].get("set", ""))
			if s != "":
				counts[s] = int(counts.get(s, 0)) + 1
	return counts


## 세트 효과 모음: {resist: {속성: 비율}, on_hit: [{status, stacks, chance}]}
static func bonuses(build: Dictionary) -> Dictionary:
	var resist: Dictionary = {}
	var on_hit: Array = []
	var counts: Dictionary = set_counts(build)
	for s: String in counts:
		var n: int = int(counts[s])
		if n >= 2:
			for e: String in set_element(s).split("|", false):
				resist[e] = maxf(float(resist.get(e, 0.0)), float(cfg()["resist_2set"]))
		if n >= 3 and cfg()["sets"].get(s, {}).has("on_hit"):
			on_hit.append(cfg()["sets"][s]["on_hit"])
	return {"resist": resist, "on_hit": on_hit}


## 받는 피해 배율: 공격 속성("a|b" 가능) 중 가장 큰 저항을 씀
static func resist_mult(resist: Dictionary, element: String) -> float:
	var best: float = 0.0
	for e: String in element.split("|", false):
		best = maxf(best, float(resist.get(e, 0.0)))
	return 1.0 - best
