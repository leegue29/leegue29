class_name Achievements
extends RefCounted
## 업적 (기획서 9-8: 드래곤 처치, 첫 합성, 첫 SSS, 첫 각성, 5인 출진, 12명 모으기, 난이도별 마지막 층 — 앞서 해보기는 40층까지).
## 목록은 tuning achievements.list, 달성은 계정 데이터(SaveManager.account.achievements = {id: 달성 시각})에
## 저장해서 난이도 슬롯과 상관없이 유지 (9-6). 저장 데이터가 없는 테스트 전투(자동 플레이 등)에서는 달성하지 않음.
## 새로 달성하면 pending에 넣고, 화면(전투 HUD·로비)이 꺼내서 알림을 보여 줌.
## Steam 업적: _unlock이 SteamService.unlock을 부름 (GodotSteam이 없으면 아무 일 없음, 시작할 때 sync_achievements로 다시 맞춤).

static var pending: Array[String] = []


static func list() -> Array:
	return DataDB.get_tuning()["achievements"]["list"]


static func _store() -> Dictionary:
	if not SaveManager.account.has("achievements") or not SaveManager.account["achievements"] is Dictionary:
		SaveManager.account["achievements"] = {}
	return SaveManager.account["achievements"]


static func is_unlocked(id: String) -> bool:
	return _store().has(id)


static func unlocked_count() -> int:
	var n: int = 0
	for a: Dictionary in list():
		if is_unlocked(String(a["id"])):
			n += 1
	return n


## 달성 처리. 새로 달성했으면 true (계정 데이터 바로 저장)
static func _unlock(id: String) -> bool:
	if is_unlocked(id) or not GameState.has_profile():
		return false
	_store()[id] = int(Time.get_unix_time_from_system())
	pending.append(id)
	SaveManager.save_account()
	SteamService.unlock(id)
	print("[Achievements] 달성: %s" % id)
	return true


## kind가 맞는 업적 중 조건(match)이 모두 같은 것을 달성
static func _check(kind: String, data: Dictionary) -> void:
	for a: Dictionary in list():
		if String(a["kind"]) != kind or is_unlocked(String(a["id"])):
			continue
		var ok: bool = true
		for k: String in a.get("match", {}):
			var want: Variant = a["match"][k]
			var got: Variant = data.get(k, "")
			if want is float or want is int:   # JSON 숫자는 실수(12.0)로 읽혀서 숫자끼리 비교
				if not (got is float or got is int) or not is_equal_approx(float(want), float(got)):
					ok = false
			elif str(want) != str(got):
				ok = false
		if ok:
			_unlock(String(a["id"]))


# ---------------------------------------------------------------- 게임 사건

static func on_boss_killed(boss_id: String) -> void:
	_check("boss_kill", {"boss": boss_id})


static func on_floor_cleared(floor_num: int) -> void:
	_check("floor_clear", {"floor": floor_num, "difficulty": int(GameState.difficulty)})


## 합성 결과 (Fusion.apply가 성공했을 때)
static func on_fusion(target: Dictionary, is_char: bool, star_up: bool) -> void:
	_check("fusion", {})
	if star_up:
		_check("awaken", {})
	if is_char and Grades.is_max(String(target["grade"])):
		_check("char_grade", {"grade": target["grade"]})


static func on_sortie(members: int) -> void:
	_check("sortie", {"members": members})


## 보유 캐릭터를 훑어봄: 등급(SSS를 카드·용병으로 얻은 경우), 종류 수(12명)
static func check_collection() -> void:
	if not GameState.has_profile():
		return
	var ids: Dictionary = {}
	for c: Dictionary in GameState.profile.get("chars", []):
		ids[c["id"]] = true
		if Grades.is_max(String(c["grade"])):
			_check("char_grade", {"grade": c["grade"]})
	_check("collect", {"kinds": ids.size()})


static func take_pending() -> Array[String]:
	var out: Array[String] = pending.duplicate()
	pending.clear()
	return out


static func title(id: String) -> String:
	return TranslationServer.translate("ACH_" + id.to_upper())


static func desc(id: String) -> String:
	return TranslationServer.translate("ACH_" + id.to_upper() + "_DESC")
