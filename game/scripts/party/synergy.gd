class_name Synergy
extends RefCounted
## 직업 시너지 (기획서 2-7). 수치는 tuning synergy.
##  - 같은 직업(직업 캐릭터 + 하위 캐릭터)이 2명 → 그 직업 스킬 쿨타임 ×0.9, 3명 이상 → ×0.8
##  - 5명이 모두 다른 직업 → 받는 속성 피해(물리 아님) ×0.9
##  - 두 직업 조합 (tuning synergy.pairs, 2026-12-06): 같이 출진하면 파티 모두에게 효과 (effects를 더함)
##  - 스테이지 유리한 직업 (tuning stage_affinity): favored_class(층) — 그 직업을 조작하면 피해·쿨타임 보너스 (FloorStage)
## 층(FloorStage)은 출진한 파티에, 로비 출진 화면은 출진 명단에 똑같이 씀.


## classes = 파티의 직업 id 목록 (하위 캐릭터도 직업으로).
## 돌려줌: {cooldown: {직업: 배율}, element_taken: 배율, team: {효과 키: 합}, lines: [화면 글]}
static func compute(classes: Array) -> Dictionary:
	var cfg: Dictionary = DataDB.get_tuning()["synergy"]
	var counts: Dictionary = {}
	for c: String in classes:
		counts[c] = int(counts.get(c, 0)) + 1
	var cd: Dictionary = {}
	var lines: Array = []
	var steps: Dictionary = cfg["same_class_cooldown"]
	for c: String in counts:
		var n: int = int(counts[c])
		var mult: float = 1.0
		for k: String in steps:
			if n >= int(k):
				mult = minf(mult, float(steps[k]))
		if mult < 1.0:
			cd[c] = mult
			lines.append(TranslationServer.translate("SYNERGY_CLASS") % [TranslationServer.translate("CLASS_" + c.to_upper()), n, roundi((1.0 - mult) * 100.0)])
	var taken: float = 1.0
	if classes.size() >= int(cfg["all_different_count"]) and counts.size() == classes.size():
		taken = float(cfg["all_different_element_taken"])
		lines.append(TranslationServer.translate("SYNERGY_ALL") % roundi((1.0 - taken) * 100.0))
	var team: Dictionary = {}
	for pair: Dictionary in cfg.get("pairs", []):
		var need: Array = pair["classes"]
		if not need.all(func(c: Variant) -> bool: return counts.has(String(c))):
			continue
		var eff: Dictionary = pair["effects"]
		for k: String in eff:
			team[k] = float(team.get(k, 0.0)) + float(eff[k])
		lines.append(TranslationServer.translate("SYNERGY_PAIR_" + String(pair["id"]).to_upper()))
	return {"cooldown": cd, "element_taken": taken, "team": team, "lines": lines}


## 이 층(스테이지 = floors_per_stage층씩)에서 유리한 직업 id ("" = 없음)
static func favored_class(floor_num: int) -> String:
	var cfg: Dictionary = DataDB.get_tuning().get("stage_affinity", {})
	var list: Array = cfg.get("classes", [])
	var per: int = maxi(int(cfg.get("floors_per_stage", 10)), 1)
	var i: int = (maxi(floor_num, 1) - 1) / per
	return String(list[i]) if i < list.size() else ""


static func affinity_cfg() -> Dictionary:
	return DataDB.get_tuning().get("stage_affinity", {})
