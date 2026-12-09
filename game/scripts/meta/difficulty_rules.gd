class_name DifficultyRules
extends RefCounted
## 난이도 3단계 (기획서 8장). 수치는 data/difficulty_combat.csv(8-2), data/difficulty_dragon_requirements.csv(8-3),
## 표에 없는 값(직업 묶음·보호막 배율·어려움 해금·시작 보너스)은 tuning difficulty.
##
## 드래곤 도전 조건 (3-6, 8-3): "화염 직업 A + A 2명" → 칸 [{classes:[mage,dwarf], grade:A, count:1}, {classes:[], grade:A, count:2}]
## 출진한 '직업 캐릭터'만 셈(하위 캐릭터 제외). 조건 미달이면
##   - 직업 칸이 빠짐 → 드래곤 '속성 보호막' (받는 피해 × shield_damage_mult), 쉬움은 보호막 없음
##   - 무엇이든 빠짐 → 파티가 받는 피해 +25% / +50% / +100%

const KEYS: Array[String] = ["easy", "normal", "hard"]
const AWAKEN_MARK: String = "★"


static func key() -> String:
	return KEYS[clampi(int(GameState.difficulty), 0, KEYS.size() - 1)]


static func cfg() -> Dictionary:
	return DataDB.get_tuning().get("difficulty", {})


## difficulty_combat.csv 의 지금 난이도 칸 글자
static func text(item: String) -> String:
	return String(DataDB.get_row("difficulty_combat", "item", item).get(key(), ""))


## "×0.7" → 0.7
static func mult(item: String) -> float:
	return DataDB.parse_multiplier(text(item), 1.0)


## 보스 공격 예고 더하기: "+0.3초" → 0.3, "-0.2초" → -0.2, "기본 (6-1)" → 0
static func telegraph_offset() -> float:
	var m: RegExMatch = RegEx.create_from_string("^\\s*([+-][0-9]+(?:\\.[0-9]+)?)").search(text("boss_telegraph"))
	return float(m.get_string(1)) if m != null else 0.0


## 드래곤 광폭화까지 초: "8분" → 480, "없음" → 0 (광폭화 안 함)
static func dragon_enrage_seconds() -> float:
	var t: String = text("dragon_enrage")
	if not t.contains("분"):
		return 0.0
	return DataDB.parse_number_at(t, 0, 0.0) * 60.0


## 섹터 카드 등급: "C·C·C·B·B·A"의 sector번째 (없으면 fallback)
static func sector_card_grade(sector: int, fallback: String) -> String:
	var parts: PackedStringArray = text("sector_card_grade").split("·", false)
	if sector < 1 or sector > parts.size():
		return fallback
	var g: String = parts[sector - 1].strip_edges()
	return g if Grades.ORDER.has(g) else fallback


static var test_damage_taken: float = -1.0   # 측정용 (autoplay --unmet_damage): 0 이상이면 표 값 대신 씀
static var test_shield: int = -1             # 측정용 (autoplay --unmet_shield): 0/1이면 표 값 대신 보호막 끔/켬


## 조건 미달 패널티: {shield: 보호막을 쓰는 난이도인지, damage_taken: 받는 피해 증가 비율}
static func under_requirement() -> Dictionary:
	var t: String = text("under_requirement")
	var m: RegExMatch = RegEx.create_from_string("\\+([0-9]+)%").search(t)
	var taken: float = float(m.get_string(1)) / 100.0 if m != null else 0.0
	# tuning difficulty.unmet_damage_override[난이도]가 있으면 표(xlsx) 값보다 먼저 (측정·임시 조정용, 평소엔 비어 있음)
	var over: Dictionary = cfg().get("unmet_damage_override", {})
	if over.has(str(int(GameState.difficulty))):
		taken = float(over[str(int(GameState.difficulty))])
	var shield: bool = t.contains("보호막") and not t.contains("보호막 없음")
	if test_shield >= 0:
		shield = test_shield == 1
	return {"shield": shield,
			"damage_taken": test_damage_taken if test_damage_taken >= 0.0 else taken}


# ---------------------------------------------------------------- 어려움 해금·시작 보너스 (8-1)

## 보통 이 층을 깨면 어려움이 열림. 앞서 해보기처럼 층이 덜 있으면 마지막 층
static func hard_unlock_floor() -> int:
	return mini(int(cfg().get("hard_unlock_floor", 120)), int(DataDB.get_tuning()["floors"].get("max_floor", 120)))


static func is_hard_unlocked() -> bool:
	return bool(SaveManager.account.get("hard_unlocked", false)) and not Demo.is_demo()   # 체험판은 어려움 없음


## 층을 깼을 때 불림. 새로 열렸으면 true
static func on_floor_cleared(floor_num: int) -> bool:
	if GameState.difficulty != GameState.Difficulty.NORMAL or floor_num < hard_unlock_floor() or is_hard_unlocked() or Demo.is_demo():
		return false
	SaveManager.account["hard_unlocked"] = true
	print("[Difficulty] 어려움 해금 (보통 %d층 클리어)" % floor_num)
	return true


# ---------------------------------------------------------------- 드래곤 도전 조건 (3-6, 8-3)

## 이 층의 조건 글자 (드래곤 층이 아니면 "")
static func requirement_text(floor_num: int) -> String:
	# tuning difficulty.requirement_override[층][난이도 키]가 있으면 표(xlsx) 값보다 먼저 (측정·임시 조정용, 평소엔 비어 있음)
	var over: Dictionary = cfg().get("requirement_override", {}).get(str(floor_num), {})
	if over.has(key()):
		return String(over[key()])
	for row: Dictionary in DataDB.get_table("difficulty_dragon_requirements"):
		if String(row.get("dragon", "")).begins_with("%d층" % floor_num):
			return String(row.get(key(), ""))
	return ""


static func grade_step(g: String) -> int:
	if g.begins_with(AWAKEN_MARK):
		return Grades.ORDER.size() - 1 + int(g.trim_prefix(AWAKEN_MARK))
	return Grades.ORDER.find(g)


## 글자 → 칸 목록 [{classes: Array[String] (비면 아무나), grade: "" | "A" | "★1", count}]
static func parse_requirement(req: String) -> Array:
	var out: Array = []
	var re: RegEx = RegEx.create_from_string("^(.*?)\\s*(SSS|SS|S|A|B|C|★[0-9])?\\s*(?:([0-9]+)명)?$")
	for part: String in req.split("+", false):
		var m: RegExMatch = re.search(part.strip_edges())
		if m == null:
			push_warning("[Difficulty] 조건을 읽지 못함: %s" % part)
			continue
		out.append({"classes": _classes_of(m.get_string(1).strip_edges()), "grade": m.get_string(2),
				"count": int(m.get_string(3)) if m.get_string(3) != "" else 1})
	return out


## "화염 직업" / "화염 직업(매직 유저·드워프)" / "팔라딘" / "파이터 또는 씨프" / "아무나" / "" → 직업 id 목록
static func _classes_of(who: String) -> Array[String]:
	var out: Array[String] = []
	if who == "" or who == "아무나":
		return out
	var names: PackedStringArray = []
	if who.contains("("):
		names = who.get_slice("(", 1).trim_suffix(")").split("·", false)
	elif cfg().get("class_groups", {}).has(who):
		for id: String in cfg()["class_groups"][who]:
			out.append(id)
		return out
	else:
		names = who.split(" 또는 ", false)
	for n: String in names:
		var found: bool = false
		for row: Dictionary in DataDB.get_table("class_base_stats"):
			if String(row.get("class_ko", "")) == n.strip_edges():
				out.append(String(row["class"]))
				found = true
		if not found:
			push_warning("[Difficulty] 모르는 직업 이름: %s" % n)
	return out


## members = [{class, grade, sub}] (하위 캐릭터는 세지 않음)
## 돌려줌: {slots: [{classes, grade, count, met}], class_ok, all_ok, has_req}
static func check(floor_num: int, members: Array) -> Dictionary:
	var slots: Array = parse_requirement(requirement_text(floor_num))
	var pool: Array = []
	for mb: Dictionary in members:
		if not bool(mb.get("sub", false)):
			pool.append({"class": String(mb["class"]), "step": grade_step(String(mb["grade"]))})
	pool.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["step"]) < int(b["step"]))
	var used: Array[int] = []
	# 직업 칸 먼저, 그다음 등급 높은 '아무나' 칸부터 (낮은 등급 캐릭터부터 씀)
	var order: Array = range(slots.size())
	order.sort_custom(func(a: int, b: int) -> bool:
		var ca: bool = not slots[a]["classes"].is_empty()
		var cb: bool = not slots[b]["classes"].is_empty()
		if ca != cb:
			return ca
		return grade_step(slots[a]["grade"]) > grade_step(slots[b]["grade"]))
	var class_ok: bool = true
	var all_ok: bool = true
	for i: int in order:
		var s: Dictionary = slots[i]
		var need: int = int(s["count"])
		var want: int = grade_step(s["grade"]) if s["grade"] != "" else 0
		for j: int in pool.size():
			if need <= 0:
				break
			var p: Dictionary = pool[j]
			if used.has(j) or int(p["step"]) < want:
				continue
			if not s["classes"].is_empty() and not s["classes"].has(p["class"]):
				continue
			used.append(j)
			need -= 1
		s["met"] = need <= 0
		if not s["met"]:
			all_ok = false
			if not s["classes"].is_empty():
				class_ok = false
	return {"slots": slots, "class_ok": class_ok, "all_ok": all_ok, "has_req": not slots.is_empty()}


## 이 층 전투에 걸리는 패널티: {shield: bool, damage_taken: float, check: check() 결과}
static func penalty(floor_num: int, members: Array) -> Dictionary:
	var c: Dictionary = check(floor_num, members)
	var under: Dictionary = under_requirement()
	if not c["has_req"] or c["all_ok"]:
		return {"shield": false, "damage_taken": 0.0, "check": c}
	return {"shield": bool(under["shield"]) and not bool(c["class_ok"]), "damage_taken": float(under["damage_taken"]), "check": c}


## 출진 명단(profile.roster) → check()용 members
static func roster_members() -> Array:
	var out: Array = []
	for uid: Variant in GameState.profile.get("roster", []):
		var c: Dictionary = Collection.char_by_uid(int(uid))
		if not c.is_empty():
			out.append({"class": Collection.class_of(c["id"]), "grade": c["grade"], "sub": Collection.is_sub(c["id"])})
	return out


## 칸 하나를 화면 글로: "매직 유저/드워프 A등급" / "아무 직업 A등급 ×2"
static func slot_label(s: Dictionary) -> String:
	var g: String = Grades.label(s["grade"], false) if Grades.ORDER.has(String(s["grade"])) else String(s["grade"])
	var n: String = " ×%d" % int(s["count"]) if int(s["count"]) > 1 else ""
	if s["classes"].is_empty():
		if g == "":
			return TranslationServer.translate("REQ_ANY_MEMBER") + n
		return TranslationServer.translate("REQ_ANY_CLASS") % g + n
	var names: PackedStringArray = []
	for c: String in s["classes"]:
		names.append(Collection.char_name(c))
	return "%s %s%s" % ["/".join(names), g, n]


## 이 층의 권장(기대) 등급: tuning balance.expected_grade_by_difficulty[난이도] [[이 층까지, 등급], ...] (전멸 안내용, 2026-12-09)
static func expected_grade(floor_num: int) -> String:
	var bal: Dictionary = DataDB.get_tuning()["balance"]
	var table: Array = bal.get("expected_grade_by_difficulty", {}).get(str(int(GameState.difficulty)), bal.get("expected_grade", []))
	for step: Variant in table:
		if floor_num <= int(step[0]):
			return String(step[1])
	return "C"
