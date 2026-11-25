class_name Synergy
extends RefCounted
## 직업 시너지 (기획서 2-7). 수치는 tuning synergy.
##  - 같은 직업(직업 캐릭터 + 하위 캐릭터)이 2명 → 그 직업 스킬 쿨타임 ×0.9, 3명 이상 → ×0.8
##  - 5명이 모두 다른 직업 → 받는 속성 피해(물리 아님) ×0.9
## 층(FloorStage)은 출진한 파티에, 로비 출진 화면은 출진 명단에 똑같이 씀.


## classes = 파티의 직업 id 목록 (하위 캐릭터도 직업으로). 돌려줌: {cooldown: {직업: 배율}, element_taken: 배율, lines: [화면 글]}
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
	return {"cooldown": cd, "element_taken": taken, "lines": lines}
