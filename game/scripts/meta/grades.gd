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


## 표시용 이름 키: 캐릭터 GRADE_C / 장비 EQUIP_GRADE_C
static func label(grade: String, equipment: bool) -> String:
	return TranslationServer.translate(("EQUIP_GRADE_" if equipment else "GRADE_") + grade)
