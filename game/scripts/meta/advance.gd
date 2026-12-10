class_name Advance
extends RefCounted
## 전직 규칙 (전직기획 v1 1장). 캐릭터 카드의 char.advance = 전직 id (blademaster…, 없으면 "").
## 수치는 data/advance_rules.csv·class_advance.csv (xlsx 56~58 시트).
## 망각의 성수 등 재료: profile.materials = {oblivion_water: n}

const OBLIVION_WATER: String = "oblivion_water"


## 캐릭터의 전직 id ("" = 전직 안 함)
static func of(c: Dictionary) -> String:
	return String(c.get("advance", ""))


static func is_advanced(c: Dictionary) -> bool:
	return of(c) != ""


## 이 캐릭터가 고를 수 있는 갈래 2개 (하위 캐릭터는 빈 배열)
static func branches(c: Dictionary) -> Array[Dictionary]:
	if Collection.is_sub(String(c["id"])):
		return []
	return DataDB.get_advances_for_class(Collection.class_of(String(c["id"])))


## 전직 id가 이 캐릭터 직업의 갈래인지
static func is_branch_of(c: Dictionary, advance_id: String) -> bool:
	for row: Dictionary in branches(c):
		if row["id"] == advance_id:
			return true
	return false


## 전직 조건 등급·레벨 (난이도별, 2026-12-07 사용자 요청 '25~35층 이후 전직'): advance_rules required_grade_N·required_level_N
static func required_grade(diff: int = -1) -> String:
	return DataDB.get_advance_rule("required_grade_%d" % (int(GameState.difficulty) if diff < 0 else diff), "S")


static func required_level(diff: int = -1) -> int:
	return int(DataDB.get_advance_rule("required_level_%d" % (int(GameState.difficulty) if diff < 0 else diff), "1"))


## 못 하는 이유 키를 화면 글로 (등급·레벨 조건은 숫자를 넣음)
static func reason_text(reason: String) -> String:
	var t: String = TranslationServer.translate(reason)
	match reason:
		"ADVANCE_NEED_GRADE":
			return t % required_grade()
		"ADVANCE_NEED_LEVEL":
			return t % required_level()
	return t


static func gold_cost() -> int:
	return int(DataDB.get_advance_rule("advance_gold", "0"))


static func readvance_gold() -> int:
	return int(DataDB.get_advance_rule("readvance_gold", "0"))


static func readvance_item() -> String:
	return DataDB.get_advance_rule("readvance_item", OBLIVION_WATER)


static func readvance_item_count() -> int:
	return int(DataDB.get_advance_rule("readvance_item_count", "1"))


## 전직할 수 있는지. 돌려줌: "" 또는 못 하는 이유 번역 키
static func can_advance(c: Dictionary, advance_id: String) -> String:
	if Collection.is_sub(String(c["id"])):
		return "ADVANCE_SUB"
	if is_advanced(c):
		return "ADVANCE_ALREADY"
	if not is_branch_of(c, advance_id):
		return "ADVANCE_WRONG_BRANCH"
	if Grades.step(String(c["grade"])) < Grades.step(required_grade()):
		return "ADVANCE_NEED_GRADE"
	if int(c.get("level", 1)) < required_level():
		return "ADVANCE_NEED_LEVEL"
	if int(GameState.profile.get("gold", 0)) < gold_cost():
		return "ADVANCE_NO_GOLD"
	return ""


## 전직 실행 (금화를 냄). 돌려줌: "" 또는 이유 키
static func advance(c: Dictionary, advance_id: String) -> String:
	var reason: String = can_advance(c, advance_id)
	if reason != "":
		return reason
	GameState.profile["gold"] = int(GameState.profile["gold"]) - gold_cost()
	c["advance"] = advance_id
	print("[Advance] %s(uid %d) → %s" % [c["id"], int(c["uid"]), advance_id])
	return ""


## 다른 갈래로 다시 전직할 수 있는지 (망각의 성수 + 금화, 레벨 1로)
static func can_readvance(c: Dictionary, advance_id: String) -> String:
	if not is_advanced(c):
		return "READVANCE_NOT_YET"
	if of(c) == advance_id:
		return "READVANCE_SAME"
	if not is_branch_of(c, advance_id):
		return "ADVANCE_WRONG_BRANCH"
	if material_count(readvance_item()) < readvance_item_count():
		return "READVANCE_NO_ITEM"
	if int(GameState.profile.get("gold", 0)) < readvance_gold():
		return "ADVANCE_NO_GOLD"
	return ""


## 재전직 실행: 성수·금화를 내고 갈래를 바꾸고 레벨·경험치를 처음으로 (등급·장비는 그대로)
static func readvance(c: Dictionary, advance_id: String) -> String:
	var reason: String = can_readvance(c, advance_id)
	if reason != "":
		return reason
	add_material(readvance_item(), -readvance_item_count())
	GameState.profile["gold"] = int(GameState.profile["gold"]) - readvance_gold()
	c["advance"] = advance_id
	c["level"] = int(DataDB.get_advance_rule("readvance_level", "1"))
	c["exp"] = 0
	print("[Advance] 재전직 %s(uid %d) → %s, 레벨 %d" % [c["id"], int(c["uid"]), advance_id, int(c["level"])])
	return ""


## 합성 결과의 갈래 (전직기획 1장): 같은 기본 직업일 때만 넘어감. 대상이 전직 안 했고 재료가 전직했으면 재료 갈래,
## 둘 다 전직했으면 대상(위에 놓은 카드) 갈래
static func after_fusion(target: Dictionary, material: Dictionary) -> String:
	if is_advanced(target) or not is_advanced(material):
		return of(target)
	if Collection.is_sub(String(target["id"])) or Collection.class_of(String(material["id"])) != Collection.class_of(String(target["id"])):
		return of(target)
	return of(material)


# ---------------------------------------------------------------- 재료 (망각의 성수)

static func material_count(id: String) -> int:
	return int(GameState.profile.get("materials", {}).get(id, 0))


static func add_material(id: String, amount: int) -> void:
	var p: Dictionary = GameState.profile
	if not p.has("materials"):
		p["materials"] = {}
	p["materials"][id] = maxi(0, material_count(id) + amount)


## 드래곤 층을 이 저장 슬롯(난이도)에서 처음 깼을 때 망각의 성수 1개. 돌려줌: 준 개수 (0 = 해당 없음)
static func on_dragon_first_clear() -> int:
	var n: int = readvance_item_count()
	add_material(readvance_item(), n)
	return n


# ---------------------------------------------------------------- 저장 검사

## 불러온 캐릭터의 advance 값 검사: 모르는 id·다른 직업 갈래·하위 캐릭터·조건 등급(난이도 중 가장 낮은 것) 미만이면 지움.
## 레벨은 안 봄 (재전직하면 1레벨이 되므로). 체험판은 등급도 안 봄 (전직한 채 시작, Demo.picks_advance) → 본편에서 불러오면 풀림. 돌려줌: 고친 수
static func sanitize_char(c: Dictionary) -> int:
	if not c.has("advance"):
		return 0
	var a: String = String(c["advance"])
	if a == "":
		return 0
	var ok: bool = is_branch_of(c, a) \
		and (Grades.step(String(c.get("grade", "C"))) >= _lowest_required_step() or Demo.picks_advance())
	if ok:
		return 0
	c["advance"] = ""
	return 1


static func _lowest_required_step() -> int:
	var low: int = 99
	for d: int in 3:
		low = mini(low, Grades.step(required_grade(d)))
	return low
