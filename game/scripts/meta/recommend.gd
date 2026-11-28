class_name Recommend
extends RefCounted
## 추천 명단·장비 (2026-11-28 플레이 테스트 보고서 4장 6번: 기본 실력이 놓치는 명단·장비를 한 번에).
## 명단: 이 층이 속한 섹터 드래곤의 도전 조건 직업 칸을 그 직업에서 가장 강한 캐릭터로 먼저 채우고,
## 서로 다른 캐릭터를 강한 순으로, 그래도 빈칸이 남으면 같은 캐릭터라도 채움 (최대 party.max_members).
## 장비: 명단 캐릭터마다 칸별로 가장 좋은 것 (등급·별·강화). 다른 명단 캐릭터가 낀 것은 뺏지 않음.
## 플레이 봇(tests/campaign_check.gd)도 같은 함수를 씀.


static func req_slots(floor_num: int) -> Array:
	var dragon_floor: int = int(ceil(float(maxi(1, floor_num)) / 20.0)) * 20
	return DifficultyRules.parse_requirement(DifficultyRules.requirement_text(dragon_floor))


static func char_score(c: Dictionary) -> int:
	return Grades.rank(c) * 100 + int(c["level"]) + (0 if Collection.is_sub(c["id"]) else 1000)


static func item_score(it: Dictionary) -> int:
	return Grades.rank(it) * 100 + int(it["enh"])


## 추천 명단 uid 목록 (지금 명단은 바꾸지 않음)
static func roster(floor_num: int) -> Array:
	var cap: int = int(DataDB.get_tuning()["party"]["max_members"])
	var chars: Array = GameState.profile["chars"].duplicate()
	chars.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return char_score(a) > char_score(b))
	var out: Array = []
	for s: Dictionary in req_slots(floor_num):
		if s["classes"].is_empty():
			continue
		var need: int = int(s["count"])
		for c: Dictionary in chars:
			if need <= 0 or out.size() >= cap:
				break
			if not out.has(int(c["uid"])) and not Collection.is_sub(c["id"]) and s["classes"].has(Collection.class_of(c["id"])):
				out.append(int(c["uid"]))
				need -= 1
	var ids: Dictionary = {}
	for uid: Variant in out:
		ids[Collection.char_by_uid(int(uid))["id"]] = true
	for c: Dictionary in chars:   # 서로 다른 캐릭터로 먼저
		if out.size() >= cap:
			break
		if not out.has(int(c["uid"])) and not ids.has(c["id"]):
			out.append(int(c["uid"]))
			ids[c["id"]] = true
	for c: Dictionary in chars:   # 빈칸이 남으면 같은 캐릭터라도 (5명 출진이 합성보다 강함)
		if out.size() >= cap:
			break
		if not out.has(int(c["uid"])):
			out.append(int(c["uid"]))
	return out


## 명단 캐릭터마다 칸별로 가장 좋은 장비를 낌. 돌려줌: 바꾼 장비 수
static func equip_best() -> int:
	var p: Dictionary = GameState.profile
	var changed: int = 0
	for uid: Variant in p["roster"]:
		var c: Dictionary = Collection.char_by_uid(int(uid))
		for slot: String in Collection.SLOTS:
			var cur: Dictionary = Collection.equipped(int(uid), slot)
			var best: Dictionary = cur
			for it: Dictionary in p["items"]:
				if Collection.item_slot(it["kind"]) != slot or not Collection.can_equip(c, it):
					continue
				var owner: int = int(it.get("owner", 0))
				if owner != 0 and owner != int(uid) and p["roster"].has(owner):
					continue   # 다른 명단 캐릭터가 쓰는 것
				if best.is_empty() or item_score(it) > item_score(best):
					best = it
			if not best.is_empty() and best != cur:
				Collection.equip(int(uid), int(best["uid"]))
				changed += 1
	return changed


## 로비 버튼: 추천 명단으로 바꾸고 장비를 낌. 지금 리더가 새 명단에 있으면 리더는 그대로.
## 돌려줌: {roster: 새 명단 수, equip: 바꾼 장비 수}
static func apply(floor_num: int) -> Dictionary:
	var p: Dictionary = GameState.profile
	var leader: int = int(p["roster"][0]) if not p["roster"].is_empty() else 0
	var r: Array = roster(floor_num)
	if leader != 0 and r.has(leader):
		r.erase(leader)
		r.push_front(leader)
	p["roster"] = r
	return {"roster": r.size(), "equip": equip_best()}
