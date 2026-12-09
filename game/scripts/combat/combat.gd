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


## 출진하는 캐릭터의 최종 능력치 (기획서 1-1, 2-1, 2-5)
## 스탯 = (직업 기본 스탯 + 레벨 성장) × 등급 배율 × (하위 캐릭터면 70%)
## 무기 공격력·마력, 방어구 방어력 = 기본 × 등급 배율 × (1 + 강화 × 4%), 반지 = HP + 기본 공격 속성
static func member_stats(class_row: Dictionary, build: Dictionary) -> Dictionary:
	var tuning: Dictionary = DataDB.get_tuning()
	var level: int = int(build.get("level", 1))
	var mult: float = Grades.stat_mult_of(build.get("grade", "C"), int(build.get("stars", 0)))
	if build.get("sub", false):
		mult *= Collection.sub_ratio("base_stats")
	var s: Dictionary = level_stats(class_row, level)
	for k: String in s:
		s[k] = float(s[k]) * mult
	# 전직 (전직기획 3장): 모든 능력치 ×1.15, 갈래 주 능력치 2개 ×1.05 더 (advance_rules.csv, class_advance.csv)
	var adv: Dictionary = {}
	if String(build.get("advance", "")) != "" and not build.get("sub", false):
		adv = DataDB.get_advance(String(build["advance"]))
	if not adv.is_empty():
		var all_mult: float = float(DataDB.get_advance_rule("stat_mult", "1"))
		var main_mult: float = float(DataDB.get_advance_rule("main_stat_mult", "1"))
		var mains: PackedStringArray = String(adv.get("main_stats", "")).split("|", false)
		for k: String in s:
			s[k] = float(s[k]) * all_mult * (main_mult if k in mains else 1.0)
	var bonus: Dictionary = advance_bonus(adv)
	var unarmed: Dictionary = tuning["unarmed"]
	var w_atk: float = float(unarmed["attack"])
	var w_mag: float = float(unarmed["magic"])
	var def: float = float(unarmed["defense"])
	if build.has("weapon"):
		var w: Dictionary = build["weapon"]
		var base: Dictionary = tuning["weapons"].get(w["kind"], {})
		w_atk = Collection.item_value(float(base.get("attack", 0)), w["grade"], int(w["enh"]), int(w.get("stars", 0)))
		w_mag = Collection.item_value(float(base.get("magic", 0)), w["grade"], int(w["enh"]), int(w.get("stars", 0)))
	if build.has("armor"):
		var a: Dictionary = build["armor"]
		def = Collection.item_value(float(tuning["armors"].get(a["kind"], {}).get("defense", 0)), a["grade"], int(a["enh"]), int(a.get("stars", 0)))
	var hp_bonus: float = 0.0
	var ring_element: String = ""
	if build.has("ring"):
		var r: Dictionary = build["ring"]
		hp_bonus = Collection.item_value(float(tuning["ring"]["hp"]), r["grade"], int(r["enh"]), int(r.get("stars", 0)))
		ring_element = String(r.get("element", ""))
	var phys: float = w_atk + s["str"] * 2.0
	if class_row.get("class", "") in ["elf", "thief"]:
		phys += s["dex"] * 2.0
	# 장비 추가 옵션 (기획서 2-1): 능력치에 바로 붙는 것만 여기서, 나머지는 opts로 넘겨 Player·FloorStage가 씀
	var ot: Dictionary = EquipOptions.totals(build)
	var o: Dictionary = ot["sum"]
	var atk_mult: float = 1.0 + float(o.get("attack_pct", 0)) / 100.0
	var out: Dictionary = {
		"max_hp": roundi((100.0 + s["con"] * 12.0 + level * 8.0 + hp_bonus) * (1.0 + float(o.get("hp_pct", 0)) / 100.0)),
		"max_mp": roundi((50.0 + (s["int"] + s["wis"]) * 5.0) * (1.0 + float(o.get("mp_pct", 0)) / 100.0) * (1.0 + float(bonus.get("mp", 0.0)))),
		"phys_attack": phys * atk_mult,
		"magic_attack": (w_mag + s["int"] * 2.5) * atk_mult,
		"holy_attack": (w_mag + s["wis"] * 2.0) * atk_mult,
		"crit_rate": 0.05 + s["dex"] * 0.003 + float(o.get("crit_rate", 0)) / 100.0 + float(bonus.get("crit", 0.0)),
		"defense": def * (1.0 + float(o.get("def_pct", 0)) / 100.0) * (1.0 + float(bonus.get("def", 0.0))),
		"ring_element": ring_element,
		"opts": o,
		"uniques": ot["unique"],
		"advance_bonus": bonus,
	}
	return out


## 전직 갈래 보정 (class_advance.csv 보정 1·2): {crit: 0.1, poise: 0.3, …}. 전직 안 했으면 {}
static func advance_bonus(adv: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for i: int in [1, 2]:
		var key: String = String(adv.get("bonus_%d" % i, ""))
		if key != "":
			out[key] = float(adv.get("bonus_%d_value" % i, 0))
	return out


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


## 7-9 재조정 HP 배율 (tuning balance.monster_hp_mult / boss_hp_mult / elite_hp_mult): [[층, 배율], ...] 사이를 직선으로
static func balance_hp_mult(kind: String, floor_num: int) -> float:
	var pts: Variant = DataDB.get_tuning()["balance"].get(kind + "_hp_mult", 1.0)
	if not pts is Array:
		return float(pts)
	var arr: Array = pts
	if floor_num <= int(arr[0][0]):
		return float(arr[0][1])
	for i: int in range(1, arr.size()):
		if floor_num <= int(arr[i][0]):
			var t: float = float(floor_num - int(arr[i - 1][0])) / float(int(arr[i][0]) - int(arr[i - 1][0]))
			return lerpf(float(arr[i - 1][1]), float(arr[i][1]), t)
	return float(arr[-1][1])


## 난이도·층 구간 배율 (tuning balance.<key>: {난이도: [[이 층까지, 배율], ...]}, 해당 없으면 1)
static func difficulty_floor_mult(key: String, floor_num: int) -> float:
	var rows: Array = DataDB.get_tuning()["balance"].get(key, {}).get(str(int(GameState.difficulty)), [])
	for r: Array in rows:
		if floor_num <= int(r[0]):
			return float(r[1])
	return 1.0


## 재도전 보정 보스 HP 배율: 1 - step × 전멸 횟수, 최소 min (tuning balance.retry_assist)
## step은 난이도별 boss_hp_step_by_difficulty가 있으면 그것 (12-08 쉬움 19·20층 드래곤 반복 줄이기)
static func retry_assist_mult(floor_num: int) -> float:
	var ra: Dictionary = DataDB.get_tuning()["balance"].get("retry_assist", {})
	if ra.is_empty():
		return 1.0
	var step: float = float(ra.get("boss_hp_step_by_difficulty", {}).get(str(GameState.difficulty), ra.get("boss_hp_step", 0.0)))
	return maxf(float(ra.get("boss_hp_min", 1.0)), 1.0 - step * GameState.retry_count(floor_num))


## 층별 몬스터 HP (기획서 4-2)
static func monster_hp(base_hp: float, floor_num: int) -> int:
	var f: float = float(floor_num - 1)
	return roundi(base_hp * (1.0 + 0.045 * f + 0.0008 * f * f))


## 층별 몬스터 공격력 (기획서 4-2)
static func monster_attack(base_attack: float, floor_num: int) -> float:
	return base_attack * (1.0 + 0.03 * float(floor_num - 1))


## 난이도 배율 (data/difficulty_combat.csv, item = monster_hp / monster_attack / gold_reward)
static func difficulty_mult(item: String) -> float:
	return DifficultyRules.mult(item)


## 스킬 표 '계수·효과'에서 계수와 타수 읽기: "90% × 5회, 광역" -> {coef 0.9, hits 5}
static func parse_skill_coef(effect: String) -> Dictionary:
	var re: RegEx = RegEx.create_from_string("([0-9]+(?:\\.[0-9]+)?)%(?:\\s*×\\s*([0-9]+))?")
	var m: RegExMatch = re.search(effect)
	if m == null:
		return {"coef": 0.0, "hits": 1}
	var hits: int = int(m.get_string(2)) if m.get_string(2) != "" else 1
	return {"coef": float(m.get_string(1)) / 100.0, "hits": maxi(hits, 1)}
