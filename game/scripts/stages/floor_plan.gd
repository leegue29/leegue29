class_name FloorPlan
extends RefCounted
## 층 설계도 만들기 (기획서 4-1 20층 패턴, 5-2 층 표, 7-1 배치 규칙).
## 같은 층은 언제나 같은 결과가 나오게 층 번호로 난수 씨앗을 정함.
##
## build(floor) 결과:
## {floor, sector, type, scene_ko, background, new_monsters[], pool[], boss_id, guests[], branch{},
##  zones: [{left, waves: [[{id, elite}, ...], ...], boss: bool}]}
## guests = 섹터 도입 층의 '큰 적' 연습 상대 (마지막 웨이브에 추가), branch = 스토리 분기 설정 (tuning floors.branches)

const ROLE_ORDER: Array[String] = ["front", "ranged", "mobile", "disrupt", "support"]


static func sector_of(floor_num: int) -> int:
	return int((floor_num - 1) / 20) + 1


static func floor_row(floor_num: int) -> Dictionary:
	var table: String = "floors_sector%d" % sector_of(floor_num)
	if not DataDB.has_table(table):
		return {}
	return DataDB.get_row(table, "floor", str(floor_num))


## "#1 고블린 정찰병, #19 목재 골렘" -> ["1", "19"]
static func parse_monster_ids(text: String) -> Array[String]:
	var out: Array[String] = []
	var re: RegEx = RegEx.create_from_string("#([0-9]+)")
	for m: RegExMatch in re.search_all(text):
		out.append(m.get_string(1))
	return out


static func background_for(floor_num: int) -> String:
	var sets: Array = DataDB.get_tuning()["floors"]["backgrounds"].get(str(sector_of(floor_num)), [])
	for s: Array in sets:
		if floor_num >= int(s[0]) and floor_num <= int(s[1]):
			return s[2]
	return "ch01"


## 이 층에 나올 몬스터: 이번 섹터에서 지금까지 나온 몬 (번호 = 첫 등장 층, 기획서 7-1).
## 19·20번째 몬은 직전 엘리트 층(18번째)에서 나옴. 종류가 floors.min_pool보다 적으면 직전 섹터 뒤쪽 몬으로 채움
static func available_monsters(floor_num: int) -> Array[String]:
	var all: Array[String] = _introduced_until(floor_num)
	var sector_first: int = (sector_of(floor_num) - 1) * 20 + 1
	var out: Array[String] = []
	var older: Array[String] = []
	for id: String in all:
		var first: int = int(DataDB.get_monster(id).get("first_floor", "1"))
		(out if first >= sector_first else older).append(id)
	var min_pool: int = int(DataDB.get_tuning()["floors"].get("min_pool", 6))
	while out.size() < min_pool and not older.is_empty():
		out.insert(0, older.pop_back())
	return out


static func _introduced_until(floor_num: int) -> Array[String]:
	var out: Array[String] = []
	var tuning_monsters: Dictionary = DataDB.get_tuning()["monsters"]
	var training: Array = DataDB.get_tuning()["floors"]["intro_training"]
	for i: int in range(1, 6):
		for row: Dictionary in DataDB.get_table("monsters_tier%d" % i):
			var id: String = row["id"]
			if not tuning_monsters.has(id) or training.has(id):
				continue
			var first: int = int(row["first_floor"])
			var in_sector: int = (first - 1) % 20 + 1
			if in_sector >= 19:
				first = first - in_sector + 18
			if first <= floor_num:
				out.append(id)
	return out


static func boss_for(floor_num: int) -> String:
	var bosses: Dictionary = DataDB.get_tuning()["bosses"]
	for id: String in bosses:
		if id.begins_with("_"):
			continue
		if int(bosses[id]["floor"]) == floor_num:
			return id
	return ""


static func build(floor_num: int) -> Dictionary:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = floor_num * 7919 + 17
	var cfg: Dictionary = DataDB.get_tuning()["floors"]
	var row: Dictionary = floor_row(floor_num)
	var type: String = row.get("type", "normal")
	var base_type: String = type.replace("_branch", "").replace("_final", "")
	var plan: Dictionary = {
		"floor": floor_num, "sector": sector_of(floor_num), "type": base_type, "scene_ko": row.get("scene", ""),
		"background": background_for(floor_num), "new_monsters": parse_monster_ids(row.get("new_monsters", "")),
		"pool": available_monsters(floor_num), "boss_id": "", "zones": [], "guests": [],
		"branch": cfg.get("branches", {}).get(str(floor_num), {}) if type.ends_with("_branch") else {},
	}
	if base_type in ["elite_boss", "midboss", "dragon_sub", "dragon"]:
		plan["boss_id"] = boss_for(floor_num)
	var layout: Array = cfg["layouts"].get(base_type, cfg["layouts"]["normal"])
	var elite_ratio: float = float(DataDB.get_tuning()["elite"]["ratio"]) if base_type == "elite_outpost" else 0.0
	for zi: int in layout.size():
		var zone: Dictionary = {"left": float(zi) * float(cfg["zone_gap"]), "waves": [], "boss": false}
		for w: Variant in layout[zi]:
			if w is String and w == "boss":
				zone["boss"] = true
				continue
			var wave: Array = _make_wave(rng, int(w), plan, elite_ratio, zi == 0 and base_type == "intro")
			zone["waves"].append(wave)
		plan["zones"].append(zone)
	var guest: String = String(cfg.get("intro_guest", {}).get(str(floor_num), ""))
	if guest != "" and not plan["zones"].is_empty() and not plan["zones"][-1]["waves"].is_empty():
		plan["zones"][-1]["waves"][-1].append({"id": guest, "elite": false})
		plan["guests"].append(guest)
	return plan


## 웨이브 하나: 역할 비율(전열 1~2, 원거리 1~2, 기동 1~2, 교란 0~1, 지원 0~1)에 맞춰 뽑고,
## 이 층의 신규 몬을 30~40% 섞음
static func _make_wave(rng: RandomNumberGenerator, size: int, plan: Dictionary, elite_ratio: float, training: bool) -> Array:
	var cfg: Dictionary = DataDB.get_tuning()["floors"]
	var pool: Array = plan["pool"]
	var new_ids: Array = []
	for id: String in plan["new_monsters"]:
		if pool.has(id):
			new_ids.append(id)
	var by_role: Dictionary = {}
	for id: String in pool:
		var role: String = DataDB.get_monster(id).get("role", "front")
		if not by_role.has(role):
			by_role[role] = []
		by_role[role].append(id)

	var picks: Array[String] = []
	# 신규 몬 30~40%
	if not new_ids.is_empty():
		var ratio: Array = cfg["new_monster_ratio"]
		var n_new: int = maxi(1, roundi(size * rng.randf_range(float(ratio[0]), float(ratio[1]))))
		for i: int in n_new:
			picks.append(new_ids[rng.randi() % new_ids.size()])
	# 나머지는 역할 칸을 최소치부터 채우고, 남으면 최대치까지
	var slots: Dictionary = cfg["role_slots"]
	var counts: Dictionary = {}
	for id: String in picks:
		var r: String = DataDB.get_monster(id).get("role", "front")
		counts[r] = int(counts.get(r, 0)) + 1
	for pass_i: int in 2:
		for role: String in ROLE_ORDER:
			if picks.size() >= size or not by_role.has(role):
				continue
			var target: int = int(slots[role][pass_i])
			while int(counts.get(role, 0)) < target and picks.size() < size:
				picks.append(by_role[role][rng.randi() % by_role[role].size()])
				counts[role] = int(counts.get(role, 0)) + 1
	while picks.size() < size:
		picks.append(pool[rng.randi() % pool.size()])

	var wave: Array = []
	for id: String in picks:
		wave.append({"id": id, "elite": rng.randf() < elite_ratio})
	if training:
		# 1층 첫 구역: 훈련 대상(목재 골렘·허수아비)을 하나씩 섞음 (기획서 4-3)
		for id: String in cfg["intro_training"]:
			if plan["new_monsters"].has(id):
				wave.append({"id": id, "elite": false, "training": true})
	return wave
