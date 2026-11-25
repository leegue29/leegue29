class_name Combat
extends RefCounted
## 전투 계산 모음. 데미지 공식(기획서 1-2)은 calc_damage 하나에만 둔다.

const CRIT_MULT: float = 1.5           # 기획서 1-2 치명 배율
const ELEMENT_WEAK: float = 1.5        # 기획서 1-2 속성 배율
const ELEMENT_RESIST: float = 0.5
const MAIN_STAT_PER_LEVEL: int = 2     # 기획서 1-1 레벨업마다 주 스탯 +2


## 최종 피해 = 공격력 × 스킬 계수 × 100/(100+방어력) × 속성 배율 × 치명 배율  (기획서 1-2)
static func calc_damage(attack: float, coef: float, defense: float,
		element_mult: float = 1.0, crit_mult: float = 1.0) -> int:
	if element_mult <= 0.0:
		return 0
	var dmg: float = attack * coef * (100.0 / (100.0 + maxf(defense, 0.0))) * element_mult * crit_mult
	return maxi(1, roundi(dmg))


static func roll_crit(crit_rate: float) -> bool:
	return randf() < crit_rate


## 레벨이 반영된 스탯 (주 스탯이 두 개면 +2를 나눠 가짐)
static func level_stats(class_row: Dictionary, level: int) -> Dictionary:
	var stats: Dictionary = {}
	for key: String in ["str", "dex", "int", "wis", "con"]:
		stats[key] = float(class_row.get(key, 0))
	var mains: PackedStringArray = String(class_row.get("main_stat", "")).split("|", false)
	if not mains.is_empty():
		var per_stat: float = float(MAIN_STAT_PER_LEVEL) / float(mains.size())
		for m: String in mains:
			if stats.has(m):
				stats[m] += per_stat * float(level - 1)
	return stats


## 스탯 → 파생 능력치 (기획서 1-1)
static func derive_stats(class_row: Dictionary, level: int, weapon: Dictionary) -> Dictionary:
	var s: Dictionary = level_stats(class_row, level)
	var weapon_attack: float = float(weapon.get("attack", 0))
	var weapon_magic: float = float(weapon.get("magic", 0))
	var phys: float = weapon_attack + s["str"] * 2.0
	if class_row.get("class", "") in ["elf", "thief"]:
		phys += s["dex"] * 2.0
	return {
		"max_hp": roundi(100.0 + s["con"] * 12.0 + level * 8.0),
		"max_mp": roundi(50.0 + (s["int"] + s["wis"]) * 5.0),
		"phys_attack": phys,
		"magic_attack": weapon_magic + s["int"] * 2.5,
		"holy_attack": weapon_magic + s["wis"] * 2.0,
		"crit_rate": 0.05 + s["dex"] * 0.003,
	}


## 속성에 맞는 공격력 (물리·독 → 물리공격, 신성 → 신성공격, 나머지 원소 → 마법공격과 물리공격 중 큰 쪽)
static func attack_for_element(stats: Dictionary, element: String) -> float:
	match element:
		"physical", "poison", "":
			return stats["phys_attack"]
		"holy":
			return maxf(stats["holy_attack"], stats["phys_attack"] * 0.8)
		_:
			return maxf(stats["magic_attack"], stats["phys_attack"])


## 속성 배율: 약점 1.5 (weakness 값은 "fire" 또는 "holy|dark" 처럼 여러 개일 수 있음)
static func element_mult(element: String, weakness: String) -> float:
	if element == "" or weakness == "" or weakness == "none":
		return 1.0
	return ELEMENT_WEAK if element in weakness.split("|") else 1.0


## 층별 몬스터 HP (기획서 4-2)
static func monster_hp(base_hp: float, floor_num: int) -> int:
	var f: float = float(floor_num - 1)
	return roundi(base_hp * (1.0 + 0.045 * f + 0.0008 * f * f))


## 층별 몬스터 공격력 (기획서 4-2)
static func monster_attack(base_attack: float, floor_num: int) -> float:
	return base_attack * (1.0 + 0.03 * float(floor_num - 1))


## 난이도 배율 (data/difficulty_combat.csv, item = monster_hp / monster_attack)
static func difficulty_mult(item: String) -> float:
	var key: String = ["easy", "normal", "hard"][GameState.difficulty]
	var row: Dictionary = DataDB.get_row("difficulty_combat", "item", item)
	return DataDB.parse_multiplier(row.get(key, ""), 1.0)


## 스킬 표 '계수·효과'에서 계수와 타수 읽기: "90% × 5회, 광역" -> {coef 0.9, hits 5}
static func parse_skill_coef(effect: String) -> Dictionary:
	var re: RegEx = RegEx.create_from_string("([0-9]+(?:\\.[0-9]+)?)%(?:\\s*×\\s*([0-9]+))?")
	var m: RegExMatch = re.search(effect)
	if m == null:
		return {"coef": 0.0, "hits": 1}
	var hits: int = int(m.get_string(2)) if m.get_string(2) != "" else 1
	return {"coef": float(m.get_string(1)) / 100.0, "hits": maxi(hits, 1)}
