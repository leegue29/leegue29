class_name Combat
extends RefCounted
## 전투 계산 모음. 데미지 공식(기획서 1-2)은 calc_damage 하나에만 둔다.

const CRIT_MULT: float = 1.5           # 기획서 1-2 치명 배율
const ELEMENT_WEAK: float = 1.5        # 기획서 1-2 속성 배율
const ELEMENT_RESIST: float = 0.5


## 최종 피해 = 공격력 × 스킬 계수 × 100/(100+방어력) × 속성 배율 × 치명 배율  (기획서 1-2)
static func calc_damage(attack: float, coef: float, defense: float,
		element_mult: float = 1.0, crit_mult: float = 1.0) -> int:
	var dmg: float = attack * coef * (100.0 / (100.0 + maxf(defense, 0.0))) * element_mult * crit_mult
	return maxi(1, roundi(dmg)) if element_mult > 0.0 else 0


static func roll_crit(crit_rate: float) -> bool:
	return randf() < crit_rate


## 스탯 → 파생 능력치 (기획서 1-1)
static func derive_stats(class_row: Dictionary, level: int, weapon_attack: float) -> Dictionary:
	var str_v: float = float(class_row.get("str", 0))
	var dex_v: float = float(class_row.get("dex", 0))
	var con_v: float = float(class_row.get("con", 0))
	var phys: float = weapon_attack + str_v * 2.0
	if class_row.get("class", "") in ["elf", "thief"]:
		phys += dex_v * 2.0
	return {
		"max_hp": roundi(100.0 + con_v * 12.0 + level * 8.0),
		"phys_attack": phys,
		"crit_rate": 0.05 + dex_v * 0.003,
	}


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
