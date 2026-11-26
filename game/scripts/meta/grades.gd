class_name Grades
extends RefCounted
## 등급 (기획서 2-1, 2-2, 2-4). 캐릭터 C~SSS와 장비 일반~신화는 같은 6단계를 씀.
## 수치는 data/grades.csv, grade_visuals.csv, gold_exp_packs.csv.

const ORDER: Array[String] = ["C", "B", "A", "S", "SS", "SSS"]


static func step(grade: String) -> int:
	return maxi(0, ORDER.find(grade))


static func from_step(i: int) -> String:
	return ORDER[clampi(i, 0, ORDER.size() - 1)]


static func is_max(grade: String) -> bool:
	return step(grade) >= ORDER.size() - 1


static func _row(grade: String) -> Dictionary:
	return DataDB.get_row("grades", "char_grade", grade)


static func stat_mult(grade: String) -> float:
	return float(_row(grade).get("stat_mult", 1.0))


static func level_cap(grade: String) -> int:
	return int(_row(grade).get("level_cap", 20))


static func enhance_cap(grade: String) -> int:
	return int(DataDB.parse_amount(_row(grade).get("enhance_cap", "+3"), 3))


## 등급 색 (data/grade_visuals.csv '대표 색'의 #RRGGBB, SSS는 첫 색)
static func color(grade: String) -> Color:
	var row: Dictionary = DataDB.get_row("grade_visuals", "step", str(step(grade) + 1))
	var re: RegEx = RegEx.create_from_string("#([0-9A-Fa-f]{6})")
	var m: RegExMatch = re.search(String(row.get("color", "")))
	return Color.html(m.get_string(1)) if m != null else Color.WHITE


static func fusion_cost(grade: String) -> int:
	var text: String = DataDB.get_row("gold_exp_packs", "grade", grade).get("fusion_cost", "")
	return int(DataDB.parse_amount(text, -1))   # 숫자가 없으면(합성 불가) -1


static func dismantle_gold(grade: String) -> int:
	return int(DataDB.parse_amount(DataDB.get_row("gold_exp_packs", "grade", grade).get("dismantle_gold", "0"), 0))


## 표시용 이름 키: 캐릭터 GRADE_C / 장비 EQUIP_GRADE_C. 각성 별이 있으면 뒤에 ★n
static func label(grade: String, equipment: bool, stars: int = 0) -> String:
	var text: String = TranslationServer.translate(("EQUIP_GRADE_" if equipment else "GRADE_") + grade)
	return text + ("★%d" % stars if stars > 0 else "")


## 보유 캐릭터·장비 항목의 등급 표시 (별 포함)
static func label_of(entry: Dictionary, equipment: bool) -> String:
	return label(String(entry["grade"]), equipment, int(entry.get("stars", 0)))


# ---------------------------------------------------------------- 각성 ★ (기획서 8-4)

static func _awk() -> Dictionary:
	return DataDB.get_tuning()["awakening"]


## 지금 난이도에서 각성이 열렸는지 (쉬움·보통은 SSS가 끝)
static func awakening_open() -> bool:
	for d: Variant in _awk()["difficulties"]:   # JSON 숫자는 실수(2.0)로 읽혀서 int로 비교
		if int(d) == int(GameState.difficulty):
			return true
	return false


static func max_stars() -> int:
	return int(_awk()["max_stars"])


## ★n 능력치 배율 (data/awakening.csv '단계' ★1~★5의 '능력치 배율')
static func star_mult(stars: int) -> float:
	for row: Dictionary in DataDB.get_table("awakening"):
		if String(row.get("단계", "")) == "★%d" % stars:
			return float(row.get("능력치 배율", 1.0))
	return stat_mult("SSS")


## 등급 + 별 → 능력치 배율 (별은 SSS에서만 의미 있음)
static func stat_mult_of(grade: String, stars: int) -> float:
	return star_mult(stars) if stars > 0 and is_max(grade) else stat_mult(grade)


## ★stars → ★stars+1 합성 1회 금화
static func awaken_cost(stars: int) -> int:
	var arr: Array = _awk()["cost"]
	return int(arr[clampi(stars, 0, arr.size() - 1)])


## 합성치 계산에 쓰는 단계: 등급 단계 + 별 (SSS★1은 SSS보다 한 단계 위)
static func rank(entry: Dictionary) -> int:
	return step(String(entry["grade"])) + int(entry.get("stars", 0))
